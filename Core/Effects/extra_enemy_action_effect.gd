class_name ExtraEnemyActionEffect
extends BaseEffect

# =========================================================
# 使符合条件的敌人在敌方回合末尾额外行动一次
# params（extra_params）：
#   enemy_id     : 目标敌人 id（留空 = 不按 id 过滤）
#   trait        : 目标必须拥有的词条 id（可选）
#   exclude_self : 是否排除施法者自身（默认 false）
#   random       : 是否随机只选一个（默认 false = 全部符合条件的）
# =========================================================


func execute(context: Dictionary) -> void:
	var enemy_id := str(params.get("enemy_id", ""))
	var trait_id := str(params.get("trait", ""))
	var exclude_self := bool(params.get("exclude_self", false))
	var pick_random := bool(params.get("random", false))
	var self_ctrl = context.get("enemy_controller")
	var bc = context.get("battle_controller")
	if bc == null or not bc.has_method("queue_extra_enemy_action"):
		_append_log("额外行动失败：缺少 battle_controller", "SYSTEM")
		return
	var candidates: Array = []
	for ctrl in bc.get_enemy_controllers():
		if ctrl == null:
			continue
		if exclude_self and self_ctrl != null and ctrl == self_ctrl:
			continue
		var data = ctrl.get_enemy_data() if ctrl.has_method("get_enemy_data") else null
		if not enemy_id.is_empty() and (data == null or str(data.id) != enemy_id):
			continue
		var owner_node: Node = ctrl.get_parent()
		if not trait_id.is_empty():
			var trait_comp = owner_node.get_node_or_null("EnemyTraitComponent")
			if trait_comp == null or not trait_comp.has_trait(trait_id):
				continue
		var life = owner_node.get_node_or_null("LifeComponent")
		if life != null and life.is_dead():
			continue
		candidates.append(ctrl)
	if candidates.is_empty():
		_append_log("牵引额外行动：无符合条件的目标", "SYSTEM")
		return
	if pick_random:
		candidates = [candidates[RunManager.rand_int(candidates.size())]]
	var queued := 0
	for ctrl in candidates:
		var data = ctrl.get_enemy_data() if ctrl.has_method("get_enemy_data") else null
		bc.queue_extra_enemy_action(ctrl)
		queued += 1
		Events.append_battle_log("%s 被丝线牵动，将再次行动！" % (data.enemy_name if data != null else "敌人"), "TURN")
	_append_log("牵绳：排队额外行动 %d 只" % queued)
