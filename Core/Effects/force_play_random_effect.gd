class_name ForcePlayRandomEffect
extends BaseEffect

# =========================================================
# 强制随机目标立即打出 1 张牌
#   - 目标是玩家：随机打出手牌 1 张
#   - 目标是友方怪物：随机打出威势中的 1 张
# 目标在「玩家 + 其他存活敌方」中随机选取（不含自身）。
# =========================================================


func execute(context: Dictionary) -> void:
	var player = context.get("player_controller")
	var self_ctrl = context.get("enemy_controller")
	var bc = context.get("battle_controller")

	var candidates: Array = []
	if player is Node:
		candidates.append(player)
	if bc != null and bc.has_method("get_enemy_controllers"):
		for ctrl in bc.get_enemy_controllers():
			if ctrl == null or ctrl == self_ctrl:
				continue
			var node = ctrl.get_parent() if ctrl is Node else null
			if node == null:
				continue
			var life = node.get_node_or_null("LifeComponent")
			if life != null and life.is_dead():
				continue
			candidates.append(ctrl)
	if candidates.is_empty():
		_append_log("牵绳提线失败：没有可选目标")
		return

	var target = candidates[RunManager.rand_int(candidates.size())]
	if target == player:
		if target.has_method("force_play_random_hand_card"):
			var played: bool = await target.force_play_random_hand_card()
			_append_log("牵绳提线：控制玩家打出随机手牌 -> %s" % str(played))
	else:
		if target.has_method("force_play_random_might_card"):
			var played_enemy: bool = await target.force_play_random_might_card()
			_append_log("牵绳提线：控制 %s 打出随机威势牌 -> %s" % [str(target.name), str(played_enemy)])
