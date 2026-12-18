class_name UndyingTraitHandler
extends EnemyTraitHandler

# =========================================================
# 不死 (Demo 1.8-P1)
# 首次致命伤害：HP 归 0 + 施加「亡魂」
# 亡魂存在期间 EnemyLifeComponent.is_dead() 为 false
# 亡魂消散时通过 on_remove_effects: force_death 真正死亡
# =========================================================

const STATUS_REGISTRY := preload("res://Generated/status_registry.gd")

var _used := false


func try_prevent_death(_source: String) -> bool:
	if _used:
		return false
	var life = get_life()
	var sc = get_status_component()
	if life == null or sc == null:
		return false
	if sc.has_status("undying_spirit"):
		return false

	var status_data = STATUS_REGISTRY.get_entry("undying_spirit")
	if status_data == null:
		push_warning("[UndyingTraitHandler] 找不到状态 undying_spirit")
		return false

	_used = true
	life.current_hp = 0

	# remaining_turns 在携带者回合开始 -1：
	# - 玩家回合致命 → 2（撑过下一次敌方回合行动）
	# - 敌方回合致命 → 1（本次行动后，下个敌方回合开始消散）
	var duration := 2 if component.get_current_side() == Phase.Side.PLAYER else 1
	sc.apply_status(
		status_data, 1, get_owner_node(), Phase.Side.ENEMY, 0,
		"trait:undying", false, false, duration, ""
	)
	Events.append_battle_log("%s 进入亡魂（剩余 %d 回合）" % [get_owner_node().name, duration], "STATUS")
	Log.d("[UndyingTraitHandler] %s 亡魂触发, duration=%d" % [get_owner_node().name, duration])
	return true
