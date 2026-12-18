extends Node

# =========================================================
# 抽卡判定回归测试 (Demo 1.9-P5)
# 覆盖：点数/颜色/花色/张数/总和/修正/不改牌堆/UI
# =========================================================

const EVALUATOR := preload("res://Core/Check/card_check_evaluator.gd")
const MERLIN := preload("res://Data/merlin.tres")

var _failures := 0


func _ready() -> void:
	Log.d("[test_card_check] ====== START ======")
	_test_rank_success()
	_test_count()
	_test_color()
	_test_suit()
	_test_value_modifier()
	_test_count_modifier()
	_test_all_piles_no_mutation()
	await _test_panel()

	Log.d("[test_card_check] ====== END ======")
	if _failures > 0:
		Log.d("[test_card_check] FAIL: %d case(s)" % _failures)
		get_tree().quit(1)
		return
	Log.d("[test_card_check] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _test_rank_success() -> void:
	var stats := _stats_with([_card(11, CardData.Suit.SPADE)])
	var node := _node(1, CardCheckNode.Subject.RANK, CardCheckNode.Comparator.GT, 10)
	var result := EVALUATOR.evaluate(node, stats, _rng())
	_assert_true("点数 >10 成功", bool(result.get("success", false)))
	_assert_eq("抽取 1 张", str(result.get("drawn", 0)), "1")


func _test_count() -> void:
	var stats := _stats_with([
		_card(8, CardData.Suit.SPADE),
		_card(9, CardData.Suit.HEART),
		_card(10, CardData.Suit.CLUB),
	])
	var node := _node(3, CardCheckNode.Subject.RANK, CardCheckNode.Comparator.GE, 8)
	node.aggregate = CardCheckNode.Aggregate.COUNT
	node.required_count = 3
	var result := EVALUATOR.evaluate(node, stats, _rng())
	_assert_true("3 张都 >=8 成功", bool(result.get("success", false)))
	_assert_eq("满足 3 张", str(result.get("matched", 0)), "3")


func _test_color() -> void:
	var stats := _stats_with([
		_card(2, CardData.Suit.HEART),
		_card(3, CardData.Suit.SPADE),
		_card(4, CardData.Suit.DIAMOND),
	])
	var node := _node(3, CardCheckNode.Subject.COLOR, CardCheckNode.Comparator.EQ, 0)
	node.aggregate = CardCheckNode.Aggregate.COUNT
	node.required_count = 2
	node.target_color = "red"
	var result := EVALUATOR.evaluate(node, stats, _rng())
	_assert_true("至少 2 张红色成功", bool(result.get("success", false)))
	_assert_eq("匹配 2 张红色", str(result.get("matched", 0)), "2")


func _test_suit() -> void:
	var stats := _stats_with([_card(2, CardData.Suit.HEART)])
	var node := _node(1, CardCheckNode.Subject.SUIT, CardCheckNode.Comparator.EQ, 0)
	node.target_suit = "Heart"
	var result := EVALUATOR.evaluate(node, stats, _rng())
	_assert_true("抽到红桃成功", bool(result.get("success", false)))


func _test_value_modifier() -> void:
	var stats := _stats_with([_card(7, CardData.Suit.SPADE)])
	stats.add_modifier("check_bonus", 1.0)
	var node := _node(1, CardCheckNode.Subject.RANK, CardCheckNode.Comparator.GE, 8)
	node.value_bonus_modifier = "check_bonus"
	var result := EVALUATOR.evaluate(node, stats, _rng())
	_assert_true("点数修正 +1 后成功", bool(result.get("success", false)))


func _test_count_modifier() -> void:
	var stats := _stats_with([
		_card(8, CardData.Suit.SPADE),
		_card(9, CardData.Suit.HEART),
		_card(2, CardData.Suit.CLUB),
	])
	stats.add_modifier("luck", 1.0)
	var node := _node(3, CardCheckNode.Subject.RANK, CardCheckNode.Comparator.GE, 8)
	node.aggregate = CardCheckNode.Aggregate.COUNT
	node.required_count = 3
	node.count_bonus_modifier = "luck"
	var result := EVALUATOR.evaluate(node, stats, _rng())
	_assert_true("成功张数修正 +1 后成功", bool(result.get("success", false)))


func _test_all_piles_no_mutation() -> void:
	var stats := _stats_with([])
	stats.draw_pile.append(_card(10, CardData.Suit.SPADE))
	stats.discard_pile.append(_card(10, CardData.Suit.HEART))
	stats.destroyed_pile.append(_card(10, CardData.Suit.CLUB))
	var before := [stats.draw_pile.size(), stats.discard_pile.size(), stats.destroyed_pile.size()]
	var node := _node(3, CardCheckNode.Subject.RANK, CardCheckNode.Comparator.GE, 1)
	var result := EVALUATOR.evaluate(node, stats, _rng())
	_assert_eq("从三个牌堆取样", str(result.get("drawn", 0)), "3")
	var after := [stats.draw_pile.size(), stats.discard_pile.size(), stats.destroyed_pile.size()]
	_assert_eq("取样不修改牌堆", str(after), str(before))


func _test_panel() -> void:
	var scene = load("res://Scenes/Exploration/card_check_panel.tscn")
	_assert_true("判定面板可加载", scene != null)
	if scene == null:
		return
	var panel = scene.instantiate()
	add_child(panel)
	var node := _node(1, CardCheckNode.Subject.RANK, CardCheckNode.Comparator.GE, 1)
	var result := EVALUATOR.evaluate(node, _stats_with([_card(10, CardData.Suit.SPADE)]), _rng())
	panel.call("show_check", node, result)
	await get_tree().process_frame
	_assert_true("判定面板显示", panel.visible)
	var cards = panel.get("cards")
	_assert_eq("判定面板显示抽牌", str(cards.get_child_count()), "1")
	var got := [false]
	panel.check_finished.connect(func(success: bool): got[0] = success)
	var btn = panel.get("continue_button")
	btn.pressed.emit()
	_assert_true("判定面板继续信号", bool(got[0]))
	panel.queue_free()


# =========================================================
# 辅助
# =========================================================

func _node(draw_count: int, subject: int, comparator: int, target: int) -> CardCheckNode:
	var node := CardCheckNode.new()
	node.title = "测试判定"
	node.prompt = "测试"
	node.draw_count = draw_count
	node.subject = subject
	node.comparator = comparator
	node.target_value = target
	node.aggregate = CardCheckNode.Aggregate.ANY
	node.required_count = 1
	return node


func _stats_with(cards: Array) -> CharacterStats:
	var stats := CharacterStats.new()
	stats.init_from_data(MERLIN)
	stats.draw_pile.clear()
	stats.discard_pile.clear()
	stats.destroyed_pile.clear()
	for card in cards:
		stats.draw_pile.append(card)
	return stats


func _card(rank: int, suit: int) -> CardInstance:
	var card := CardInstance.new()
	card.rank = rank
	card.suit = suit
	card.id = "test_%d_%d" % [suit, rank]
	card.instance_id = card.id
	return card


func _rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	return rng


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
