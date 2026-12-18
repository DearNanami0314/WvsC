class_name ThickSkinTraitHandler
extends EnemyTraitHandler

# =========================================================
# 厚皮
# 受到伤害时按参数减少伤害，默认 1 点
# 参数：enemies.csv traits 中的 amount（可调）
# =========================================================


func modify_incoming_damage(amount: int, _damage_type: String) -> int:
	var reduction := maxi(int(params.get("amount", 1)), 0)
	if reduction <= 0:
		return amount
	var result := maxi(amount - reduction, 0)
	if result < amount:
		Events.append_battle_log("厚皮：伤害减少 %d 点。" % (amount - result), "DAMAGE")
	return result
