extends Node

# =========================================================
# 怪物牌堆 单元测试 (Demo 1.4)
# 验证：构建 52 张 / 抽牌 / 弃牌 / 抽空后洗回
# 用法：godot --headless --path . res://tests/test_monster_deck.tscn
# =========================================================

const MonsterDeckScript := preload("res://Core/Combat/monster_deck.gd")

var _failures := 0


func _ready() -> void:
	Log.d("[test_monster_deck] ====== START ======")
	_failures = 0
	var deck = MonsterDeckScript.new()

	_assert_eq("构建 52 张", str(deck.get_draw_count()), "52")

	# 确定性检查：整副牌含 12 张面牌（J/Q/K × 4 花色）
	var face_count := 0
	for c in deck.draw_pile:
		if c is CardData and (c as CardData).rank >= 11:
			face_count += 1
	_assert_eq("整副含 12 张 J/Q/K 面牌", str(face_count), "12")

	var hand: Array = deck.draw(5)
	_assert_eq("抽 5 张", str(hand.size()), "5")
	_assert_eq("抽后剩 47", str(deck.get_draw_count()), "47")

	deck.discard(hand)
	_assert_eq("弃牌 5 张", str(deck.get_discard_count()), "5")

	# 抽空剩余
	var rest: Array = deck.draw(47)
	_assert_eq("抽空剩余 47", str(rest.size()), "47")
	_assert_eq("牌堆空", str(deck.get_draw_count()), "0")

	# 把已抽的放入弃牌堆后，应洗回补足
	deck.discard(rest)
	var again: Array = deck.draw(10)
	_assert_eq("抽空后洗回并抽 10 张", str(again.size()), "10")
	_assert_true("洗回后可继续", deck.get_draw_count() > 0)

	Log.d("[test_monster_deck] ====== END ======")
	if _failures > 0:
		Log.d("[test_monster_deck] FAIL: %d cases" % _failures)
		get_tree().quit(1)
	else:
		Log.d("[test_monster_deck] ALL PASS")
	get_tree().quit(0)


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
