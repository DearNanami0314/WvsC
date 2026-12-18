extends Node

# =========================================================
# 塔罗抽牌流程单元测试 (Demo 1.4 P1)
# 验证：
#   - 首抽 3 张 / 后续 1+2（候选池轮换）
#   - select_card 把选中牌放入 path_slots，其余进入 candidate_pool
#   - 重要剧情牌优先（get_priority_choice）
#   - 存档/读档保留 candidate_pool / path_slots / current_choices
# 用法：godot --headless --path . res://tests/test_tarot_draw_flow.tscn
# =========================================================

const TarotStateScript := preload("res://Core/Tarot/tarot_state.gd")
const TarotCardScript := preload("res://CustomResources/tarot_card.gd")
const TarotDeckScript := preload("res://CustomResources/tarot_deck.gd")

var _failures := 0


func _make_deck(middle_count: int, story_first_middle: bool = false):
	var deck = TarotDeckScript.new()
	deck.deck_id = "draw_test"
	deck.display_name = "Draw Test"
	var start_card = TarotCardScript.new()
	start_card.card_id = "start"
	start_card.display_name = "Start"
	start_card.is_stage_start = true
	deck.cards.append(start_card)
	for i in range(middle_count):
		var c = TarotCardScript.new()
		c.card_id = "m%d" % i
		c.display_name = "M%d" % i
		if story_first_middle and i == 0:
			c.is_story = true
		deck.cards.append(c)
	var end_card = TarotCardScript.new()
	end_card.card_id = "end"
	end_card.display_name = "End"
	end_card.is_stage_end = true
	deck.cards.append(end_card)
	return deck


func _ready() -> void:
	Log.d("[test_tarot_draw_flow] ====== START ======")
	_failures = 0

	_test_first_draw_and_candidate_pool()
	_test_priority_choice()
	_test_save_load_roundtrip()
	_test_duplicate_card_id()
	_test_begin_resolve()

	Log.d("[test_tarot_draw_flow] ====== END ======")
	if _failures > 0:
		Log.d("[test_tarot_draw_flow] FAIL: %d cases" % _failures)
		get_tree().quit(1)
	else:
		Log.d("[test_tarot_draw_flow] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


# =========================================================
# Test 1: 首抽 3，后续 1+2，候选池轮换
# =========================================================
func _test_first_draw_and_candidate_pool() -> void:
	var deck = _make_deck(6)
	var state = TarotStateScript.new()
	state.start_stage(deck, 4242, [])
	var pending_before: int = state.deck_pending.size()

	_assert_true("is_first_draw 初始为 true", state.is_first_draw())
	var choices = state.draw_choices(true)
	_assert_eq("首抽 3 张", str(choices.size()), "3")
	_assert_eq("首抽后 deck_pending 减 3", str(state.deck_pending.size()), str(pending_before - 3))
	_assert_true("抽牌后 is_first_draw=false", not state.is_first_draw())

	var chosen: String = choices[1]
	state.select_card(chosen)
	_assert_eq("path_slots 1 张", str(state.path_slots.size()), "1")
	_assert_eq("path_slots[0]=chosen", state.path_slots[0], chosen)
	_assert_eq("candidate_pool 2 张", str(state.candidate_pool.size()), "2")
	_assert_true("candidate_pool 不含 chosen", not state.has_candidate(chosen))

	var pending_before_2: int = state.deck_pending.size()
	var choices2 = state.draw_choices(false)
	_assert_eq("后续抽 3 张 (2 候选 + 1 新)", str(choices2.size()), "3")
	_assert_eq("后续抽后 deck_pending 减 1", str(state.deck_pending.size()), str(pending_before_2 - 1))
	_assert_true("候选池已清空", state.get_candidate_pool().is_empty())

	var chosen2: String = choices2[0]
	state.select_card(chosen2)
	_assert_eq("path_slots 2 张", str(state.path_slots.size()), "2")
	_assert_eq("candidate_pool 重新填 2 张", str(state.candidate_pool.size()), "2")


# =========================================================
# Test 2: 重要剧情牌优先
# =========================================================
func _test_priority_choice() -> void:
	var deck = _make_deck(6)
	var state = TarotStateScript.new()
	state.start_stage(deck, 777, [])
	state.draw_choices(true)
	# 首张应为 is_stage_start 的 start 牌
	var priority: String = state.get_priority_choice(deck)
	_assert_eq("priority = start (剧情首牌)", TarotState.card_id_of(priority), "start")


# =========================================================
# Test 3: 存档/读档保留抽牌视图状态
# =========================================================
func _test_save_load_roundtrip() -> void:
	var deck = _make_deck(5)
	var state = TarotStateScript.new()
	state.start_stage(deck, 31337, [])
	var choices = state.draw_choices(true)
	state.select_card(choices[0])

	var saved: Dictionary = state.export_save()
	var restored = TarotStateScript.new()
	restored.load_from_save(saved, null)

	_assert_eq("读档 path_slots", str(restored.path_slots.size()), str(state.path_slots.size()))
	_assert_eq("读档 candidate_pool", str(restored.candidate_pool.size()), str(state.candidate_pool.size()))
	_assert_eq("读档 deck_pending", str(restored.deck_pending.size()), str(state.deck_pending.size()))
	_assert_true("读档 has_drawn_once", restored.has_drawn_once)


# =========================================================
# Test 4: 重复 card_id（倒吊人复制）不会导致候选池少牌
# =========================================================
func _test_duplicate_card_id() -> void:
	var state = TarotStateScript.new()
	# 直接构造"三选一中两张相同 id"（模拟 copy_cards 复制同名牌）
	state.current_choices.append("dup")
	state.current_choices.append("dup")
	state.current_choices.append("other")
	state.deck_pending.append("new1")
	state.deck_pending.append("new2")
	state.has_drawn_once = true

	state.select_card("dup")
	_assert_eq("选重复牌后候选池保留另一张（2）", str(state.candidate_pool.size()), "2")
	_assert_true("候选池仍含 dup", state.has_candidate("dup"))
	_assert_true("候选池含 other", state.has_candidate("other"))

	var choices = state.draw_choices(false)
	_assert_eq("下次抽牌仍为 3 张（2 候选 + 1 新）", str(choices.size()), "3")


# =========================================================
# Test 5: 新流程 begin_resolve 记录当前牌 + consume 归入已翻开
# =========================================================
func _test_begin_resolve() -> void:
	var deck = _make_deck(4)
	var state = TarotStateScript.new()
	state.start_stage(deck, 99, [])
	var choices = state.draw_choices(true)
	var handle: String = choices[0]
	state.select_card(handle)
	state.begin_resolve(handle)
	_assert_eq("begin_resolve 设 current_card_id", state.current_card_id, handle)
	_assert_true("begin_resolve 进入 deck_consuming", state.deck_consuming.has(handle))
	state.consume_current()
	_assert_eq("consume 后 current_card_id 清空", state.current_card_id, "")
	_assert_true("consume 后进入 deck_revealed", state.deck_revealed.has(handle))


# =========================================================
# 断言辅助
# =========================================================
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
