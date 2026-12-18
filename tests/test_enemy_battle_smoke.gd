extends Node

# =========================================================
# 怪物机制战斗装配 冒烟测试 (Demo 1.4)
# 验证：battle.tscn 可加载、敌人已注入独立怪物牌堆与技能表
# 用法：godot --headless --path . res://tests/test_enemy_battle_smoke.tscn
# =========================================================

var _failures := 0


func _ready() -> void:
	Log.d("[test_enemy_battle_smoke] ====== START ======")
	_failures = 0

	var scene = load("res://Battle/battle.tscn")
	_assert_true("battle.tscn 可加载", scene != null)
	if scene == null:
		_finish()
		return
	var inst = scene.instantiate()
	add_child(inst)
	await get_tree().process_frame
	await get_tree().process_frame

	var ctrls: Array = inst.get_enemy_controllers()
	_assert_true("生成了敌人", ctrls.size() > 0)
	if ctrls.size() > 0:
		var ctrl = ctrls[0]
		_assert_true("敌人有技能表", ctrl._data != null and ctrl._data.skills.size() > 0)
		_assert_true("敌人注入了怪物牌堆", ctrl._monster_deck != null)
		_assert_true("威势在 1-10", ctrl._data.might >= 1 and ctrl._data.might <= 10)
		# 威势格（牌条）存在且可用
		var bar = ctrl.get_parent().get_node_or_null("EnemyCardBar")
		_assert_true("敌人有威势格牌条", bar != null)
		if bar != null:
			bar.begin_turn(3)
			_assert_eq("牌条生成 3 格子", str(bar._slots.size()), "3")
			var cards := [_card(0, 5), _card(1, 6), _card(2, 7)]
			for c in cards:
				await bar.add_card(c)
			await bar.highlight_pattern([cards[0]])
			_assert_true("高亮后首格为牌型牌", bar._slot_cards[0] == cards[0])
			await bar.consume_pattern([cards[0]])
			_assert_true("结算后移除牌型牌", not bar._slot_cards.has(cards[0]))

	_finish()


func _card(suit: int, rank: int) -> CardData:
	var c := CardData.new()
	c.suit = suit as CardData.Suit
	c.rank = rank
	c.id = "%d_%d" % [suit, rank]
	c.display_name = c.get_short_text()
	return c


func _finish() -> void:
	Log.d("[test_enemy_battle_smoke] ====== END ======")
	if _failures > 0:
		Log.d("[test_enemy_battle_smoke] FAIL: %d cases" % _failures)
		get_tree().quit(1)
	else:
		Log.d("[test_enemy_battle_smoke] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _assert_true(label: String, cond: bool) -> void:
	if cond:
		Log.d("  PASS %s" % label)
	else:
		_failures += 1
		Log.d("  FAIL %s (期望 true)" % label)


func _assert_eq(label: String, actual: Variant, expected: Variant) -> void:
	if str(actual) == str(expected):
		Log.d("  PASS %s" % label)
	else:
		_failures += 1
		Log.d("  FAIL %s: actual=%s expected=%s" % [label, str(actual), str(expected)])
