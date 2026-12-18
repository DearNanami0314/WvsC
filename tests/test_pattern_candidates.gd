extends Node

# =========================================================
# 多牌型候选 测试（Demo 1.4：同花顺右键切换）
# 验证 PatternEngine.detect_all 返回全部满足的牌型（按优先级降序），detect 取最高优先级
# 用法：godot --headless --path . res://tests/test_pattern_candidates.tscn
# =========================================================

const PatternEngineScript := preload("res://Core/Pattern/pattern_engine.gd")
const PatternTypesScript := preload("res://Core/Pattern/pattern_types.gd")

var _failures := 0
var _pe = PatternEngineScript.new()
var T = PatternTypesScript.Type


func _card(suit: int, rank: int) -> CardData:
	var c := CardData.new()
	c.suit = suit as CardData.Suit
	c.rank = rank
	c.id = "%d_%d" % [suit, rank]
	return c


func _ready() -> void:
	Log.d("[test_pattern_candidates] ====== START ======")
	_failures = 0

	# 同花顺：应同时满足 同花 + 顺子
	var sf := [_card(0, 6), _card(0, 7), _card(0, 8), _card(0, 9), _card(0, 10)]
	var all_sf: Array = _pe.detect_all(sf)
	_assert_eq("同花顺 候选数 = 2", str(all_sf.size()), "2")
	_assert_eq("同花顺 首选 = 同花", str(all_sf[0]), str(T.FLUSH))
	_assert_eq("同花顺 次选 = 顺子", str(all_sf[1]), str(T.STRAIGHT))
	_assert_eq("detect 取最高优先级 = 同花", str(_pe.detect(sf)), str(T.FLUSH))

	# 仅顺子
	var st := [_card(0, 5), _card(1, 6), _card(2, 7), _card(3, 8), _card(0, 9)]
	_assert_eq("纯顺子 候选数 = 1", str(_pe.detect_all(st).size()), "1")
	_assert_eq("纯顺子 = 顺子", str(_pe.detect(st)), str(T.STRAIGHT))

	# 仅同花
	var fl := [_card(2, 2), _card(2, 5), _card(2, 8), _card(2, 11), _card(2, 13)]
	_assert_eq("纯同花 候选数 = 1", str(_pe.detect_all(fl).size()), "1")
	_assert_eq("纯同花 = 同花", str(_pe.detect(fl)), str(T.FLUSH))

	# 葫芦
	var fh := [_card(0, 9), _card(1, 9), _card(2, 9), _card(0, 4), _card(1, 4)]
	_assert_eq("葫芦 候选数 = 1", str(_pe.detect_all(fh).size()), "1")
	_assert_eq("葫芦 = 葫芦", str(_pe.detect(fh)), str(T.FULL_HOUSE))

	# 其它牌型
	_assert_eq("对子", str(_pe.detect([_card(0, 5), _card(1, 5)])), str(T.PAIR))
	_assert_eq("三条", str(_pe.detect([_card(0, 5), _card(1, 5), _card(2, 5)])), str(T.THREE_OF_A_KIND))
	_assert_eq("四条", str(_pe.detect([_card(0, 5), _card(1, 5), _card(2, 5), _card(3, 5)])), str(T.FOUR_OF_A_KIND))
	_assert_eq("单张", str(_pe.detect([_card(0, 5)])), str(T.SINGLE))

	# 无效：两对（5 张既非葫芦/同花/顺子）
	var two_pair := [_card(0, 14 - 13), _card(1, 1), _card(0, 13), _card(1, 13), _card(2, 12)]
	_assert_eq("两对 = 无效", str(_pe.detect(two_pair)), str(T.INVALID))
	_assert_eq("两对 候选数 = 0", str(_pe.detect_all(two_pair).size()), "0")

	Log.d("[test_pattern_candidates] ====== END ======")
	if _failures > 0:
		Log.d("[test_pattern_candidates] FAIL: %d cases" % _failures)
		get_tree().quit(1)
	else:
		Log.d("[test_pattern_candidates] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _assert_eq(label: String, actual: Variant, expected: Variant) -> void:
	if str(actual) == str(expected):
		Log.d("  PASS %s" % label)
	else:
		_failures += 1
		Log.d("  FAIL %s: actual=%s expected=%s" % [label, str(actual), str(expected)])
