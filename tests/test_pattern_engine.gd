extends SceneTree

const PatternEngineScript := preload("res://Core/Pattern/pattern_engine.gd")
const PatternTypesScript := preload("res://Core/Pattern/pattern_types.gd")
const CardDataScript := preload("res://CustomResources/card_data.gd")


func _init() -> void:
	Log.d("[test_pattern_engine] ====== 开始 ======")

	var engine := PatternEngineScript.new()
	var failures := 0

	# -------------------------
	# 回归测试（MVP 既有功能）
	# -------------------------
	failures += _assert_eq(
		"空数组=INVALID",
		engine.detect([]),
		PatternTypesScript.Type.INVALID
	)

	failures += _assert_eq(
		"单张",
		engine.detect([_make_card(7, CardDataScript.Suit.SPADE)]),
		PatternTypesScript.Type.SINGLE
	)

	failures += _assert_eq(
		"对子",
		engine.detect([
			_make_card(9, CardDataScript.Suit.HEART),
			_make_card(9, CardDataScript.Suit.CLUB),
		]),
		PatternTypesScript.Type.PAIR
	)

	failures += _assert_eq(
		"三条",
		engine.detect([
			_make_card(12, CardDataScript.Suit.SPADE),
			_make_card(12, CardDataScript.Suit.HEART),
			_make_card(12, CardDataScript.Suit.DIAMOND),
		]),
		PatternTypesScript.Type.THREE_OF_A_KIND
	)

	failures += _assert_eq(
		"2张不同点数=INVALID",
		engine.detect([
			_make_card(3, CardDataScript.Suit.SPADE),
			_make_card(5, CardDataScript.Suit.HEART),
		]),
		PatternTypesScript.Type.INVALID
	)

	failures += _assert_eq(
		"3张非同点数=INVALID",
		engine.detect([
			_make_card(3, CardDataScript.Suit.SPADE),
			_make_card(5, CardDataScript.Suit.HEART),
			_make_card(7, CardDataScript.Suit.CLUB),
		]),
		PatternTypesScript.Type.INVALID
	)

	# -------------------------
	# 新增牌型：四条
	# -------------------------
	failures += _assert_eq(
		"四条",
		engine.detect([
			_make_card(8, CardDataScript.Suit.SPADE),
			_make_card(8, CardDataScript.Suit.HEART),
			_make_card(8, CardDataScript.Suit.CLUB),
			_make_card(8, CardDataScript.Suit.DIAMOND),
		]),
		PatternTypesScript.Type.FOUR_OF_A_KIND
	)

	failures += _assert_eq(
		"4张非同点数=INVALID",
		engine.detect([
			_make_card(8, CardDataScript.Suit.SPADE),
			_make_card(8, CardDataScript.Suit.HEART),
			_make_card(8, CardDataScript.Suit.CLUB),
			_make_card(7, CardDataScript.Suit.DIAMOND),
		]),
		PatternTypesScript.Type.INVALID
	)

	# -------------------------
	# 新增牌型：顺子
	# -------------------------
	failures += _assert_eq(
		"顺子(3-7)",
		engine.detect([
			_make_card(3, CardDataScript.Suit.SPADE),
			_make_card(4, CardDataScript.Suit.HEART),
			_make_card(5, CardDataScript.Suit.CLUB),
			_make_card(6, CardDataScript.Suit.DIAMOND),
			_make_card(7, CardDataScript.Suit.SPADE),
		]),
		PatternTypesScript.Type.STRAIGHT
	)

	failures += _assert_eq(
		"顺子(A低: A-5)",
		engine.detect([
			_make_card(1, CardDataScript.Suit.SPADE),
			_make_card(2, CardDataScript.Suit.HEART),
			_make_card(3, CardDataScript.Suit.CLUB),
			_make_card(4, CardDataScript.Suit.DIAMOND),
			_make_card(5, CardDataScript.Suit.SPADE),
		]),
		PatternTypesScript.Type.STRAIGHT
	)

	failures += _assert_eq(
		"顺子(A高: 10-J-Q-K-A)",
		engine.detect([
			_make_card(10, CardDataScript.Suit.SPADE),
			_make_card(11, CardDataScript.Suit.HEART),
			_make_card(12, CardDataScript.Suit.CLUB),
			_make_card(13, CardDataScript.Suit.DIAMOND),
			_make_card(1, CardDataScript.Suit.SPADE),
		]),
		PatternTypesScript.Type.STRAIGHT
	)

	failures += _assert_eq(
		"非顺子(2-3-4-5-7)=INVALID",
		engine.detect([
			_make_card(2, CardDataScript.Suit.SPADE),
			_make_card(3, CardDataScript.Suit.HEART),
			_make_card(4, CardDataScript.Suit.CLUB),
			_make_card(5, CardDataScript.Suit.DIAMOND),
			_make_card(7, CardDataScript.Suit.SPADE),
		]),
		PatternTypesScript.Type.INVALID
	)

	# -------------------------
	# 新增牌型：同花
	# -------------------------
	failures += _assert_eq(
		"同花(全黑桃)",
		engine.detect([
			_make_card(2, CardDataScript.Suit.SPADE),
			_make_card(5, CardDataScript.Suit.SPADE),
			_make_card(8, CardDataScript.Suit.SPADE),
			_make_card(10, CardDataScript.Suit.SPADE),
			_make_card(13, CardDataScript.Suit.SPADE),
		]),
		PatternTypesScript.Type.FLUSH
	)

	failures += _assert_eq(
		"非同花(混花色)=INVALID",
		engine.detect([
			_make_card(2, CardDataScript.Suit.SPADE),
			_make_card(5, CardDataScript.Suit.SPADE),
			_make_card(8, CardDataScript.Suit.SPADE),
			_make_card(10, CardDataScript.Suit.HEART),
			_make_card(13, CardDataScript.Suit.SPADE),
		]),
		PatternTypesScript.Type.INVALID
	)

	# -------------------------
	# 新增牌型：葫芦
	# -------------------------
	failures += _assert_eq(
		"葫芦(3+2)",
		engine.detect([
			_make_card(7, CardDataScript.Suit.SPADE),
			_make_card(7, CardDataScript.Suit.HEART),
			_make_card(7, CardDataScript.Suit.CLUB),
			_make_card(4, CardDataScript.Suit.DIAMOND),
			_make_card(4, CardDataScript.Suit.SPADE),
		]),
		PatternTypesScript.Type.FULL_HOUSE
	)

	failures += _assert_eq(
		"葫芦(2+3顺序)",
		engine.detect([
			_make_card(4, CardDataScript.Suit.SPADE),
			_make_card(4, CardDataScript.Suit.HEART),
			_make_card(7, CardDataScript.Suit.CLUB),
			_make_card(7, CardDataScript.Suit.DIAMOND),
			_make_card(7, CardDataScript.Suit.SPADE),
		]),
		PatternTypesScript.Type.FULL_HOUSE
	)

	# -------------------------
	# 优先级与边界
	# -------------------------
	failures += _assert_eq(
		"同花顺→返回FLUSH",
		engine.detect([
			_make_card(3, CardDataScript.Suit.SPADE),
			_make_card(4, CardDataScript.Suit.SPADE),
			_make_card(5, CardDataScript.Suit.SPADE),
			_make_card(6, CardDataScript.Suit.SPADE),
			_make_card(7, CardDataScript.Suit.SPADE),
		]),
		PatternTypesScript.Type.FLUSH
	)

	failures += _assert_eq(
		"6张=INVALID",
		engine.detect([
			_make_card(1, CardDataScript.Suit.SPADE),
			_make_card(2, CardDataScript.Suit.SPADE),
			_make_card(3, CardDataScript.Suit.SPADE),
			_make_card(4, CardDataScript.Suit.SPADE),
			_make_card(5, CardDataScript.Suit.SPADE),
			_make_card(6, CardDataScript.Suit.SPADE),
		]),
		PatternTypesScript.Type.INVALID
	)

	Log.d("[test_pattern_engine] ====== 结束 ======")
	if failures > 0:
		Log.d("[test_pattern_engine] FAIL: %d case(s) failed" % failures)
		quit(1)

	Log.d("[test_pattern_engine] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _make_card(rank: int, suit: int) -> CardData:
	var card := CardDataScript.new()
	card.rank = rank
	card.suit = suit
	card.id = "%d_%d" % [suit, rank]
	return card


func _assert_eq(label: String, actual, expected) -> int:
	if actual == expected:
		Log.d("  ✓ %s" % label)
		return 0

	Log.d("  ✗ %s: expected=%s, actual=%s" % [label, str(expected), str(actual)])
	return 1
