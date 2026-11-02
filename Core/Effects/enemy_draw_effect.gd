class_name EnemyDrawEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 敌方威势补牌（从怪物牌堆摸牌给敌方手牌，并重算计划）
# params:
#   amount: int        默认 1
#   target: String     "skill"(默认) / "all_enemies"
# =========================================================


func execute(context: Dictionary) -> void:
	var amount := _param_int(context, "amount", 1)
	var targets := _resolve_targets(context)

	var total := 0
	for t in targets:
		if t != null and t.has_method("refill_planned"):
			total += await t.refill_planned(amount)

	_append_log("敌方补威势: %d 张（amount=%d）" % [total, amount])
