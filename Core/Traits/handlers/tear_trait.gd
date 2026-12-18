class_name TearTraitHandler
extends EnemyTraitHandler

# =========================================================
# 撕裂
# 造成伤害时额外造成 N 点伤害，默认 2
# 参数：enemies.csv traits 中的 amount（可调）
# =========================================================


func modify_outgoing_damage(amount: int, _damage_type: String) -> int:
	return amount + maxi(int(params.get("amount", 2)), 0)


func get_label() -> String:
	return "撕裂 %d" % maxi(int(params.get("amount", 2)), 0)
