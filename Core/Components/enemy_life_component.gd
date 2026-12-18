class_name EnemyLifeComponent
extends "res://Core/Components/life_component.gd"

# =========================================================
# 敌方生命组件 (Demo 0.95 → 1.8-P1)
# 职责：take_damage() 直接扣 HP，HP <= 0 发送 died → Events.enemy_died(index)
# 1.8-P1：
#   - 致命伤害前先询问 EnemyTraitComponent（不死）
#   - 亡魂(undying_spirit)存在时 HP=0 也不判死
#   - force_death() 无视 HP 强制死亡（亡魂消散）
# =========================================================

var enemy_index: int = -1

## 防止重复广播死亡
var _death_emitted := false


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
	if amount <= 0 or _death_emitted:
		return

	var before := current_hp
	current_hp = current_hp - amount
	Log.d("[EnemyLifeComponent] 受伤: -%d HP (%d→%d), source=%s" % [amount, before, current_hp, source])

	var hp_trait_comp = get_parent().get_node_or_null("EnemyTraitComponent")
	if hp_trait_comp != null and hp_trait_comp.has_method("after_damage_taken"):
		hp_trait_comp.after_damage_taken(amount)

	if current_hp <= 0:
		# 亡魂期间：HP 0 也不死
		if _has_undying_spirit():
			Log.d("[EnemyLifeComponent] HP<=0 但存在亡魂，暂不死亡")
			return
		# 首次致命：询问词条（不死）
		var trait_comp = get_parent().get_node_or_null("EnemyTraitComponent")
		if trait_comp != null and trait_comp.has_method("try_prevent_death"):
			if trait_comp.try_prevent_death(source):
				Log.d("[EnemyLifeComponent] 死亡被词条阻止（不死）")
				return
		_die(source)


func heal(amount: int) -> int:
	# HP<=0（含亡魂状态）不能被治疗
	if amount <= 0 or current_hp <= 0 or _death_emitted:
		return 0

	var before := current_hp
	current_hp = mini(current_hp + amount, max_hp)
	var actual := current_hp - before
	Log.d("[EnemyLifeComponent] 治疗: +%d HP (%d→%d)" % [actual, before, current_hp])
	return actual


func is_dead() -> bool:
	if _death_emitted:
		return true
	if current_hp > 0:
		return false
	if _has_undying_spirit():
		return false
	var trait_comp = get_parent().get_node_or_null("EnemyTraitComponent")
	if trait_comp != null and trait_comp.has_method("is_death_protected") and trait_comp.is_death_protected():
		return false
	return true


## 无视 HP 强制死亡（亡魂消散 / 调试）
func force_death() -> void:
	if _death_emitted:
		return
	current_hp = 0
	_die("undying_spirit")


# =========================================================
# 内部
# =========================================================

func _die(source: String) -> void:
	if _death_emitted:
		return
	_death_emitted = true
	_emit_death(source)
	Events.append_battle_log("敌人死亡: source=%s" % source, "DEATH")
	Events.enemy_died.emit(enemy_index)


func _has_undying_spirit() -> bool:
	var sc = get_parent().get_node_or_null("StatusComponent")
	return sc != null and sc.has_method("has_status") and sc.has_status("undying_spirit")
