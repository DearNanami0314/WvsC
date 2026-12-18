class_name SummonEnemyEffect
extends BaseEffect

# =========================================================
# 召唤敌人（通用）
# params（extra_params）：enemy_id
# =========================================================


func execute(context: Dictionary) -> void:
	var enemy_id := str(params.get("enemy_id", ""))
	var bc = context.get("battle_controller")
	if enemy_id.is_empty() or bc == null or not bc.has_method("spawn_enemy_by_id"):
		_append_log("召唤失败：缺少 enemy_id 或 battle_controller", "SYSTEM")
		return
	if bc.has_method("has_free_enemy_slot") and not bc.has_free_enemy_slot():
		_append_log("召唤失败：场上已达 %d 个敌人生存上限" % BattleConfig.MAX_ENEMIES, "SYSTEM")
		Events.append_battle_log("场上已满（最多 %d 个敌人），%s 无法召唤。" % [BattleConfig.MAX_ENEMIES, enemy_id], "TURN")
		return
	var summoner = context.get("enemy_controller")
	var spawned = bc.spawn_enemy_by_id(enemy_id, summoner)
	if spawned != null:
		Events.append_battle_log("召唤了 %s！" % enemy_id, "TURN")
	_append_log("召唤 %s -> %s" % [enemy_id, str(spawned != null)])
