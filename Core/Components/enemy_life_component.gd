class_name EnemyLifeComponent
extends "res://Core/Components/life_component.gd"

# =========================================================
# 敌方生命组件 (Demo 0.95)
# 职责：take_damage() 直接扣 HP，HP <= 0 发送 died → Events.enemy_died(index)
# =========================================================

var enemy_index: int = -1


# =========================================================
# 生命周期
# =========================================================

func _ready() -> void:
	current_hp = max_hp


# =========================================================
# 公开接口（重写基类）
# =========================================================

func take_damage(amount: int, source: String) -> void:
	Log.d("[DBG-EnemyLife] take_damage 被调用: amount=%d source=%s current_hp=%d" % [amount, source, current_hp])
	if amount <= 0 or is_dead():
		return

	var before := current_hp
	current_hp = current_hp - amount
	Log.d("[EnemyLifeComponent] 受伤: -%d HP (%d→%d), source=%s" % [amount, before, current_hp, source])

	if current_hp <= 0:
		_emit_death(source)
		Events.append_battle_log("敌人死亡: source=%s" % source, "DEATH")
		Events.enemy_died.emit(enemy_index)


func heal(amount: int) -> int:
	if amount <= 0 or is_dead():
		return 0

	var before := current_hp
	current_hp = mini(current_hp + amount, max_hp)
	var actual := current_hp - before
	Log.d("[EnemyLifeComponent] 治疗: +%d HP (%d→%d)" % [actual, before, current_hp])
	return actual


func is_dead() -> bool:
	return current_hp <= 0
