class_name SymbiosisTraitHandler
extends EnemyTraitHandler

# =========================================================
# 伴生
# 领导者死亡前自身不会死亡；领导者死亡时立即死亡。
# 参数：leader（enemy_index 或 enemy_id）
# =========================================================


func _leader_index() -> int:
	var raw = params.get("leader", -1)
	if raw is int or raw is float:
		return int(raw)
	var bc = _battle_controller()
	if bc == null or not bc.has_method("get_enemy_controllers"):
		return -1
	var leader_id := str(raw)
	for ctrl in bc.get_enemy_controllers():
		if ctrl == null or not ctrl.has_method("get_enemy_data"):
			continue
		var data = ctrl.get_enemy_data()
		if data != null and str(data.id) == leader_id:
			return int(ctrl.get_enemy_index()) if ctrl.has_method("get_enemy_index") else int(ctrl.get("_enemy_index"))
	return -1


func _leader_alive() -> bool:
	var idx := _leader_index()
	var own := _enemy_index()
	if idx < 0 or idx == own:
		return false
	var bc = _battle_controller()
	if bc == null or not bc.has_method("get_enemy_controllers"):
		return false
	for ctrl in bc.get_enemy_controllers():
		if ctrl == null:
			continue
		var cidx := int(ctrl.get_enemy_index()) if ctrl.has_method("get_enemy_index") else int(ctrl.get("_enemy_index"))
		if cidx != idx:
			continue
		var life = ctrl.get_parent().get_node_or_null("LifeComponent")
		return life != null and not life.is_dead()
	return false


func is_death_protected() -> bool:
	return _leader_alive()


func try_prevent_death(_source: String) -> bool:
	if not _leader_alive():
		return false
	var life = get_life()
	if life != null:
		life.current_hp = 0
	Events.append_battle_log("%s 受伴生保护，不会死亡" % get_owner_node().name, "STATUS")
	return true


func on_enemy_died(index: int) -> void:
	if index == _enemy_index() or index != _leader_index():
		return
	var life = get_life()
	if life != null and not life.is_dead():
		Events.append_battle_log("%s 的领导者死亡，随之消散！" % get_owner_node().name, "DEATH")
		life.force_death()


func _battle_controller():
	if component != null and component.has_method("get_battle_controller"):
		return component.get_battle_controller()
	return null


func _enemy_index() -> int:
	if component != null and component.has_method("get_enemy_index"):
		return int(component.get_enemy_index())
	return -1
