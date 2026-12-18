extends Node

# =========================================================
# 持有型(buff)牌销毁即失效 端到端测试（Demo 1.4）
# 验证：
#   - 战斗开始时 ♣J → 荆棘 1 层、♠J → bonus_damage +1
#   - 销毁 ♣J → 荆棘移除；销毁 ♠J → bonus_damage 归零
# 用法：godot --headless --path . res://tests/test_hold_destroy.tscn
# =========================================================

var _failures := 0


func _ready() -> void:
	Log.d("[test_hold_destroy] ====== START ======")
	_failures = 0

	var scene = load("res://Battle/battle.tscn")
	_assert_true("battle.tscn 可加载", scene != null)
	if scene == null:
		_finish()
		return
	var battle = scene.instantiate()
	add_child(battle)
	await get_tree().process_frame
	await get_tree().process_frame

	var pc = battle.get_node_or_null("PlayerController")
	_assert_true("存在 PlayerController", pc != null)
	if pc == null:
		_finish()
		return
	var dm = pc.deck_manager
	var sc = pc.get_node_or_null("StatusComponent")
	var cs = battle.character_stats

	# --- 初始：♣J 在牌库 → 荆棘 1；♠J → bonus_damage 1 ---
	_assert_eq("初始 荆棘 = 1（♣J 在牌库）", str(sc.get_status_stacks("thorns")), "1")
	_assert_eq("初始 bonus_damage = 1（♠J）", str(cs.bonus_damage), "1")

	# --- 销毁 ♣J ---
	var clubs_j = _find_card(dm, "clubs_j")
	_assert_true("牌库中存在 ♣J", clubs_j != null)
	if clubs_j != null:
		_remove_from_piles(dm, clubs_j)
		dm.destroy_card(clubs_j)          # 触发 Events.card_destroyed → 延后刷新
	await _frames(3)
	_assert_eq("销毁 ♣J 后 荆棘 = 0", str(sc.get_status_stacks("thorns")), "0")

	# --- 销毁 ♠J ---
	var spades_j = _find_card(dm, "spades_j")
	_assert_true("牌库中存在 ♠J", spades_j != null)
	if spades_j != null:
		_remove_from_piles(dm, spades_j)
		dm.destroy_card(spades_j)
	await _frames(3)
	_assert_eq("销毁 ♠J 后 bonus_damage = 0", str(cs.bonus_damage), "0")

	_finish()


func _frames(n: int) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _find_card(dm, card_id: String):
	for c in dm.draw_pile:
		if c is CardData and c.id == card_id:
			return c
	for c in dm.discard_pile:
		if c is CardData and c.id == card_id:
			return c
	return null


func _remove_from_piles(dm, card) -> void:
	dm.draw_pile.erase(card)
	dm.discard_pile.erase(card)


func _finish() -> void:
	Log.d("[test_hold_destroy] ====== END ======")
	if _failures > 0:
		Log.d("[test_hold_destroy] FAIL: %d cases" % _failures)
		get_tree().quit(1)
	else:
		Log.d("[test_hold_destroy] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _assert_eq(label: String, actual: Variant, expected: Variant) -> void:
	if str(actual) == str(expected):
		Log.d("  PASS %s" % label)
	else:
		_failures += 1
		Log.d("  FAIL %s: actual=%s expected=%s" % [label, str(actual), str(expected)])


func _assert_true(label: String, cond: bool) -> void:
	if cond:
		Log.d("  PASS %s" % label)
	else:
		_failures += 1
		Log.d("  FAIL %s (期望 true)" % label)
