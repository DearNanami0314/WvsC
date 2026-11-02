class_name EnemyDiscardEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 敌方威势弃牌（弃掉敌方本回合抽出的手牌，并重算计划）
# params:
#   amount: int        默认 1
#   random: bool       默认 false（从最前面弃）
#   target: String     "skill"(默认) / "all_enemies"
# =========================================================


func execute(context: Dictionary) -> void:
	var amount := _param_int(context, "amount", 1)
	var random := bool(params.get("random", false))
	var targets := _resolve_targets(context)

	var total := 0
	for t in targets:
		if t != null and t.has_method("discard_planned"):
			total += await t.discard_planned(amount, random)

	_append_log("敌方弃威势: %d 张（amount=%d）" % [total, amount])
