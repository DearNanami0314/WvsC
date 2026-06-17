class_name StripBlockEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 削甲效果 (Demo 0.8)
# 职责：通过 BattleAPI.strip_block() 削弱目标护甲
# =========================================================


func execute(context: Dictionary) -> void:
	var amount: int = int(params.get("amount", 0))
	var targets: Array = context.get("targets", [])
	var applied := 0

	for target in targets:
		if target is Node:
			BattleAPI.strip_block(target as Node, amount)
			applied += 1

	_append_log("削甲效果：amount=%d, applied=%d" % [amount, applied])
