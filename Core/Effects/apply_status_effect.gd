class_name ApplyStatusEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 施加状态效果 (Demo 0.7)
# 职责：读取 StatusData 配置，在目标身上施加状态
# params 约定：
#   - status_data: StatusData   # 拖入 .tres
#   - stacks: int              # 层数，默认 1
# =========================================================


func _bound_bonus_of(source_node) -> int:
	if source_node == null or not (source_node is Node):
		return 0
	var comp = source_node.get_node_or_null("EnemyTraitComponent")
	if comp != null and comp.has_method("get_bound_bonus"):
		return maxi(int(comp.get_bound_bonus()), 0)
	return 0


func execute(context: Dictionary) -> void:
	var status_data: StatusData = params.get("status_data") as StatusData
	var stacks: int = _param_int(context, "stacks", 1)
	stacks += BattleQuery.environment_bonus(context, "status_stacks_bonus")
	stacks = maxi(stacks, 0)
	# 独立持续时间：默认 -1 = 永久；常驻/持有效果通常不填
	var duration_turns: int = _param_int(context, "duration", -1)
	# 伤害交互状态（弱点/抗力/免疫）的运行时伤害类型；可写 damage_type 列或 extra_params.damage_type_id
	var damage_type_id: String = str(params.get("damage_type_id", params.get("damage_type", "")))

	if status_data == null:
		_append_log("施加状态跳过：status_data 为空")
		return

	var targets: Array = _resolve_targets(context)
	if targets.is_empty():
		_append_log("施加状态跳过：无目标")
		return

	# 从 context 读释放者侧别（默认 -1 = 未设置）
	var caster_side: int = int(context.get("caster_side", -1))
	var source_node = context.get("source_node")
	var bound_bonus := 0
	if status_data.id == "bound" and caster_side == Phase.Side.ENEMY:
		bound_bonus = _bound_bonus_of(source_node)
	# 从 context 读衰减延迟（默认 0 = 不延迟；战斗开始时 hold_sequence 等场景传 1）
	var decay_delay: int = int(context.get("decay_delay", 0))
	# 来源标识（如 "hold:clubs_j"）：同 id 不同来源的状态各自独立，便于按来源整体移除
	var source_id: String = str(context.get("status_source_id", ""))

	var applied := 0
	for target in targets:
		if target == null:
			continue

		# 查找目标上的 StatusComponent
		var comp: StatusComponent = null
		if target is Node:
			if target.has_node("StatusComponent"):
				comp = target.get_node("StatusComponent") as StatusComponent
			else:
				# 组件不在target上 → 查父节点（如 EnemyUI → Enemy_0）
				var parent = target.get_parent()
				if parent and parent.has_node("StatusComponent"):
					comp = parent.get_node("StatusComponent") as StatusComponent

		if comp == null:
			_append_log("施加状态跳过：目标无 StatusComponent")
			continue

		comp.apply_status(
			status_data, stacks + (bound_bonus if target != source_node else 0), source_node, caster_side, decay_delay, source_id,
			bool(params.get("force_stack", false)),
			bool(params.get("ignore_max_stacks", false)),
			duration_turns,
			damage_type_id
		)
		applied += 1

	_append_log("施加状态效果：%s x%d → %d 目标" % [status_data.status_name, stacks, applied])