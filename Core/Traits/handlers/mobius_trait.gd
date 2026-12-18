class_name MobiusTraitHandler
extends EnemyTraitHandler

# =========================================================
# 莫比乌斯
# 首次生命降至 50% 或以下时，立即回到满血（每场战斗一次）。
# =========================================================

var _used := false


func after_damage_taken(_amount: int) -> void:
	if _used:
		return
	var life = get_life()
	if life == null:
		return
	if float(life.current_hp) > float(life.max_hp) * 0.5:
		return
	_used = true
	life.current_hp = life.max_hp
	var owner = get_owner_node()
	var owner_name: String = str(owner.name) if owner != null else "?"
	Events.append_battle_log("莫比乌斯：%s 的生命回到满值！" % owner_name, "STATUS")
	Log.d("[MobiusTraitHandler] %s 触发莫比乌斯，回到满血" % owner_name)
