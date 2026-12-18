class_name CorrodeTraitHandler
extends EnemyTraitHandler

# =========================================================
# 腐蚀 (Demo 1.8-P1)
# 该敌人造成伤害时，在护甲吸收之前额外削减目标护甲
# 通过 BattleAPI.strip_block 同步执行，保证时序
# =========================================================


func before_damage(target: Node, _amount: int, _damage_type: String) -> void:
	var strip := int(params.get("amount", 2))
	if strip <= 0 or target == null:
		return
	BattleAPI.strip_block(target, strip)
	Events.append_battle_log("%s 腐蚀：削减 %s 的 %d 点护甲" % [get_owner_node().name, target.name, strip], "DAMAGE")
