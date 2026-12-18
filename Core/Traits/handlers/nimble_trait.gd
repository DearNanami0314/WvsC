class_name NimbleTraitHandler
extends EnemyTraitHandler

# =========================================================
# 灵巧
# 战斗开始时获得 N 层闪避，默认 2
# 参数：enemies.csv traits 中的 amount（可调）
# =========================================================

const STATUS_REGISTRY := preload("res://Generated/status_registry.gd")


func on_battle_start() -> void:
	var amount := maxi(int(params.get("amount", 2)), 0)
	if amount <= 0:
		return
	var sc = get_status_component()
	if sc == null:
		return

	var status_data = STATUS_REGISTRY.get_entry("divine_shield")
	if status_data == null:
		push_warning("[NimbleTraitHandler] 找不到状态: divine_shield")
		return

	sc.apply_status(
		status_data, amount, get_owner_node(), Phase.Side.ENEMY, 0,
		"trait:" + str(data.id), false, false, -1, ""
	)
	Events.append_battle_log("%s 获得词条：%s" % [get_owner_node().name, get_label()], "STATUS")


func get_label() -> String:
	return "灵巧 %d" % maxi(int(params.get("amount", 2)), 0)
