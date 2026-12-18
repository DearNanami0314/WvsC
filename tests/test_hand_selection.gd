extends Node

# =========================================================
# 手牌选择/牌型回归测试
# 复现：手牌重绘后旧 CardUI 未移除，选中两张 9 被统计成四张 → 四条
# =========================================================

const HAND_UI_SCENE := preload("res://Scenes/UI/hand_ui.tscn")
const SPADES_9 := preload("res://Data/Cards/spades_9.tres")
const SPADES_2 := preload("res://Data/Cards/spades_2.tres")

var _failures := 0


func _ready() -> void:
	Log.d("[test_hand_selection] ====== START ======")

	var hand = HAND_UI_SCENE.instantiate()
	add_child(hand)
	await get_tree().process_frame

	# 4 张 9 + 10 张 2 = 14 张手牌
	var cards: Array = []
	for i in range(4):
		cards.append(CardInstance.from_template(SPADES_9))
	for i in range(10):
		cards.append(CardInstance.from_template(SPADES_2))

	hand._render_cards(cards)
	await get_tree().process_frame

	# 只选两张 9
	hand._on_card_ui_clicked(cards[0])
	hand._on_card_ui_clicked(cards[1])
	_assert_eq("选中两张", str(hand.selected_cards.size()), "2")
	_assert_true("两张 9 是对子", hand._pattern_candidates.has(PatternTypes.Type.PAIR))
	_assert_true("不应是四条", not hand._pattern_candidates.has(PatternTypes.Type.FOUR_OF_A_KIND))

	# 模拟一次手牌重绘（抽牌/状态变化）
	hand._render_cards(cards)
	await get_tree().process_frame
	_assert_eq("重绘后仍只统计两张", str(hand.selected_cards.size()), "2")
	_assert_true("重绘后仍是对子", hand._pattern_candidates.has(PatternTypes.Type.PAIR))
	_assert_true("重绘后仍不是四条", not hand._pattern_candidates.has(PatternTypes.Type.FOUR_OF_A_KIND))

	# 超过屏幕能容纳的数量时应使用负间距重叠
	hand._apply_hand_spacing(20)
	_assert_true("超量手牌自动重叠", hand._last_hand_separation < 0)

	hand.queue_free()
	await get_tree().process_frame

	Log.d("[test_hand_selection] ====== END ======")
	if _failures > 0:
		Log.d("[test_hand_selection] FAIL: %d case(s)" % _failures)
		get_tree().quit(1)
		return
	Log.d("[test_hand_selection] ALL PASS")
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
