class_name EvolveEnemyEffect
extends BaseEffect

# =========================================================
# 敌人原地进化为另一个敌人（保留站位/索引）
# params（extra_params）：enemy_id
# =========================================================


func execute(context: Dictionary) -> void:
	var enemy_id := str(params.get("enemy_id", ""))
	var bc = context.get("battle_controller")
	var ctrl = context.get("enemy_controller")
	if enemy_id.is_empty() or bc == null or ctrl == null or not bc.has_method("evolve_enemy"):
		_append_log("进化失败：缺少 enemy_id / battle_controller / enemy_controller")
		return
	bc.evolve_enemy(ctrl, enemy_id)
	_append_log("敌人进化 -> %s" % enemy_id)
