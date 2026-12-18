class_name SilkGlandTraitHandler
extends EnemyTraitHandler

# =========================================================
# 丝腺
# 职责：给敌方施加束缚时，额外增加层数。
# 数值来自 enemies.csv traits 里的 amount，默认 1。
# =========================================================


func get_bound_bonus() -> int:
	return maxi(int(params.get("amount", 1)), 0)
