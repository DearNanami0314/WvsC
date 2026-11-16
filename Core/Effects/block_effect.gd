class_name BlockEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 护甲效果 (Demo 0.8)
# 职责：通过 BattleAPI.add_block() 为目标增加护甲
# =========================================================


func execute(context: Dictionary) -> void:
	if _skip_if_not_battle_start(context):
		return
	var amount: int = _param_int(context, "amount", 0)
	amount += BattleQuery.environment_bonus(context, "block_bonus")
	amount = maxi(amount, 0)
	var targets: Array = _resolve_targets(context)
	var applied := 0

	for target in targets:
		if target is Node:
			BattleAPI.add_block(target as Node, amount)
			applied += 1

	_append_log("护甲效果：amount=%d, applied=%d" % [amount, applied])
