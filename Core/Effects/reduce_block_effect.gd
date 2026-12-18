class_name ReduceBlockEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 减少目标护甲 (Demo 1.9)
#
# params:
#   amount      : int   要减少的护甲值；<= 0 或不填 = 清空目标当前护甲
#   amount_expr : String 动态表达式，例如 "info.target_block"
#   target      : String "skill"(默认) / "self" / "all_enemies"
#
# 行为：
#   - 只对当前有护甲的目标生效
#   - 实际减少量不会超过目标当前护甲
# =========================================================


func execute(context: Dictionary) -> void:
	var targets: Array = _resolve_targets(context)
	var amount: int = _param_int(context, "amount", 0)
	var stripped_total := 0
	var affected := 0

	for target in targets:
		if not (target is Node):
			continue
		var current := BattleQuery.block(target as Node)
		if current <= 0:
			continue
		var strip_amount := amount if amount > 0 else current
		var stripped := BattleAPI.strip_block(target as Node, strip_amount)
		if stripped > 0:
			stripped_total += stripped
			affected += 1

	_append_log("减少护甲：stripped=%d, affected=%d, amount=%d" % [
		stripped_total, affected, amount,
	])
