class_name CleanseEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 驱散效果 (Demo 0.95)
# 职责：清除目标单位上的可驱散状态
#
# params 约定：
#   target_scope: String   # 目标范围
#       "self"              # 自身
#       "single_ally"       # 选择一个友方（暂只支持自身）
#       "all_allies"        # 全体友方（暂只支持自身）
#       "single_enemy"      # 选择一个敌人
#       "all_enemies"       # 全体敌人
#   filter_mode: String     # 状态过滤模式
#       "all"               # 所有可驱散状态
#       "positive"          # 仅正面状态
#       "negative"          # 仅负面状态
#       "specific"          # 指定状态ID列表
#   status_ids: Array       # filter_mode="specific" 时生效，指定要驱散的状态ID
#   amount: int             # 最多驱散几个状态（0=全部）
# =========================================================


func execute(context: Dictionary) -> void:
	var target_scope: String = str(params.get("target_scope", "self"))
	var filter_mode: String = str(params.get("filter_mode", "all"))
	var status_ids: Array = params.get("status_ids", [])
	var max_cleanse: int = int(params.get("amount", 0))  # 0=无限制

	var targets: Array = _resolve_cleanse_targets(target_scope, context)
	if targets.is_empty():
		_append_log("驱散跳过：无目标")
		return

	var total_cleansed := 0
	for target in targets:
		if not (target is Node):
			continue
		var sc = target.get_node_or_null("StatusComponent")
		if sc == null or not sc.has_method("get_statuses"):
			continue

		var to_remove: Array = []
		var statuses: Array = sc.get_statuses()

		for status in statuses:
			# 词条来源的状态不可驱散（如怪物词条「弱点 5 灼烧」）
			if str(status.source_id).begins_with("trait:"):
				continue
			# 卡牌「持有时」提供的状态由重算管理，不在这里驱散
			# （打出时提供的 cardstatus:play: 状态可以正常驱散）
			if str(status.source_id).begins_with("cardstatus:hand:"):
				continue
			# 只驱散可驱散的
			if not status.data.dispellable:
				continue

			# 按过滤模式筛选
			if not _matches_filter(status, filter_mode, status_ids):
				continue

			to_remove.append(status)

		# 限制数量
		if max_cleanse > 0 and to_remove.size() > max_cleanse:
			to_remove = to_remove.slice(0, max_cleanse)

		# 执行移除
		for status in to_remove:
			sc.remove_status(status)
			total_cleansed += 1

	_append_log("驱散完成：移除 %d 个状态（目标 %d 个）" % [total_cleansed, targets.size()])


func _resolve_cleanse_targets(scope: String, context: Dictionary) -> Array:
	match scope:
		"self":
			var pc = context.get("player_controller")
			return [pc] if pc != null else []
		"targets", "skill":
			return context.get("targets", [])
		"all_enemies":
			# 从 BattleController 获取所有敌人
			var bc = _get_battle_controller()
			if bc and bc.has_method("get_enemy_controllers"):
				var result: Array = []
				for ctrl in bc.get_enemy_controllers():
					var parent = ctrl.get_parent()
					if parent:
						result.append(parent)
				return result
			return []
		"single_enemy":
			# 从 context 获取选中的敌人
			var enemy_target = context.get("enemy_target")
			return [enemy_target] if enemy_target != null else []
		"all_allies":
			# 暂时只支持自身（未来扩展召唤物后改为所有友方）
			var pc = context.get("player_controller")
			return [pc] if pc != null else []
		"single_ally":
			# 暂时只支持自身
			var pc = context.get("player_controller")
			return [pc] if pc != null else []
		_:
			return []


func _matches_filter(status, mode: String, ids: Array) -> bool:
	match mode:
		"all":
			return true
		"positive":
			return status.data.disposition == StatusData.Disposition.POSITIVE
		"negative":
			return status.data.disposition == StatusData.Disposition.NEGATIVE
		"specific":
			return status.data.id in ids
		_:
			return false


func _get_battle_controller() -> Node:
	var ml = Engine.get_main_loop()
	if ml == null:
		return null
	var root = ml.get("root") as Node
	if root == null:
		return null
	return root.get_node_or_null("Battle")
