extends Node

# =========================================================
# TarotState 单元测试 (Demo 1.1 P1-T6)
# 验证：
#   - start_stage 洗牌首尾固定、order_constraints 满足、长度正确
#   - reveal_next/consume_current 状态流转
#   - is_stage_complete 判断
#   - 5 种操控效果各分支
#   - export_save / load_from_save 圆环
# 用法：godot --headless --path . res://tests/test_tarot_state.tscn
# 注：用 extends Node + _ready 模式支持 await
# =========================================================

const TarotStateScript := preload("res://Core/Tarot/tarot_state.gd")
const TarotCardScript := preload("res://CustomResources/tarot_card.gd")
const TarotDeckScript := preload("res://CustomResources/tarot_deck.gd")
const RunConfigScript := preload("res://CustomResources/run_config.gd")
const TarotManipulationEffectScript := preload("res://Core/Effects/tarot_manipulation_effect.gd")
const AutoChoiceProviderScript := preload("res://Core/Choice/providers/auto_choice_provider.gd")

var _failures := 0


# =========================================================
# 辅助：构造测试用 deck
# =========================================================

## 构造一副含 1 start + len(middle_tags) middle + 1 end 共 N+2 张牌的 deck
func _make_test_deck(middle_tags, with_constraints) -> Variant:
	var deck = TarotDeckScript.new()
	deck.deck_id = "test_stage"
	deck.display_name = "Test Stage"
	# start 牌
	var start_card = TarotCardScript.new()
	start_card.card_id = "start"
	start_card.display_name = "Start"
	start_card.is_stage_start = true
	start_card.tags = PackedStringArray(["narrative"])
	# 用 append 而非整组赋值, 避开 Array[TarotCard] 强类型转换
	deck.cards.append(start_card)
	# middle 牌
	for i in range(middle_tags.size()):
		var c = TarotCardScript.new()
		c.card_id = "m%d" % i
		c.display_name = "Middle %d" % i
		c.tags = middle_tags[i]
		deck.cards.append(c)
	# end 牌
	var end_card = TarotCardScript.new()
	end_card.card_id = "end"
	end_card.display_name = "End"
	end_card.is_stage_end = true
	end_card.tags = PackedStringArray(["boss"])
	deck.cards.append(end_card)
	# order_constraints 是 Array[Dictionary] 强类型, 逐项 append 兼容
	deck.order_constraints.clear()
	for c in with_constraints:
		deck.order_constraints.append(c)
	return deck


# =========================================================
# 入口: _ready
# =========================================================

func _ready() -> void:
	Log.d("[test_tarot_state] ====== START ======")
	_failures = 0

	_test_shuffle_fixed_ends()
	_test_reveal_and_consume()
	_test_stage_complete()
	_test_order_constraints()
	_test_special_pool_take()
	await _test_insert_card_from_hidden()
	await _test_insert_card_from_special()
	await _test_delay_card()
	await _test_remove_by_tag()
	await _test_fetch_by_tag()
	await _test_choose_three()
	_test_save_load_cycle()
	_test_discarded_in_stage()

	Log.d("[test_tarot_state] ====== END ======")
	if _failures > 0:
		Log.d("[test_tarot_state] FAIL: %d cases" % _failures)
		get_tree().quit(1)
	else:
		Log.d("[test_tarot_state] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


# =========================================================
# Test 1: 洗牌首尾固定
# =========================================================
func _test_shuffle_fixed_ends() -> void:
	var deck = _make_test_deck(
		[PackedStringArray(["a"]), PackedStringArray(["b"]), PackedStringArray(["c"])],
		[]
	)
	var state = TarotStateScript.new() as TarotState
	state.start_stage(deck, 12345, [])
	var top = state.deck_pending[state.deck_pending.size() - 1]
	var bottom = state.deck_pending[0]
	_assert_eq("shuffle: Top=start", TarotState.card_id_of(top), "start")
	_assert_eq("shuffle: Bottom=end", TarotState.card_id_of(bottom), "end")
	_assert_eq("shuffle: count=5", str(state.deck_pending.size()), "5")


# =========================================================
# Test 2: reveal_next / consume_current 状态流转
# =========================================================
func _test_reveal_and_consume() -> void:
	var deck = _make_test_deck([PackedStringArray(["m"])], [])
	var state = TarotStateScript.new()
	state.start_stage(deck, 999, [])
	_assert_eq("初始 current_card_id 空", state.current_card_id, "")
	_assert_eq("初始 deck_consuming 空", str(state.deck_consuming.size()), "0")
	var card = state.reveal_next(deck)
	_assert_eq("reveal_next 返回首张", card.card_id if card else "", "start")
	_assert_eq("翻牌后 current_card_id", TarotState.card_id_of(state.current_card_id), "start")
	_assert_eq("翻牌后 deck_consuming 1 张", str(state.deck_consuming.size()), "1")
	_assert_eq("翻牌后 deck_pending 减 1", str(state.deck_pending.size()), "2")
	state.consume_current()
	_assert_eq("消化后 current_card_id 清空", state.current_card_id, "")
	_assert_eq("消化后 deck_consuming 空", str(state.deck_consuming.size()), "0")
	_assert_eq("消化后 deck_revealed 1 张", str(state.deck_revealed.size()), "1")
	_assert_eq("消化后 deck_revealed[0]=start", TarotState.card_id_of(state.deck_revealed[0]), "start")


# =========================================================
# Test 3: is_stage_complete
# =========================================================
func _test_stage_complete() -> void:
	var deck = _make_test_deck([PackedStringArray(["m"])], [])
	var state = TarotStateScript.new()
	state.start_stage(deck, 1, [])
	_assert_eq("初始关卡未结束", str(state.is_stage_complete()), "false")
	while state.deck_pending.size() > 0:
		var c = state.reveal_next(deck)
		if c == null:
			break
		state.consume_current()
	_assert_eq("全翻完关卡结束", str(state.is_stage_complete()), "true")


# =========================================================
# Test 4: order_constraints 约束生效
# =========================================================
func _test_order_constraints() -> void:
	var middle_tags = [
		PackedStringArray(["x"]),
		PackedStringArray(["y"]),
		PackedStringArray(["z"]),
	]
	var constraints = [{ "before": "m0", "after": "m1" }]
	var deck = _make_test_deck(middle_tags, constraints)
	var state = TarotStateScript.new()
	state.start_stage(deck, 42, [])
	var pos_m0 = _find_pos(state.deck_pending, "m0")
	var pos_m1 = _find_pos(state.deck_pending, "m1")
	_assert_true("order_constraints: m0 索引 > m1 索引 (m0 先翻)", pos_m0 > pos_m1)


# =========================================================
# Test 5: special_tarot_pool 移除式 take
# =========================================================
func _test_special_pool_take() -> void:
	var special_card = TarotCardScript.new()
	special_card.card_id = "special_x"
	special_card.display_name = "Special X"
	special_card.tags = PackedStringArray(["special"])
	# 用强类型 Array[TarotCard] 避开类型不匹配
	var special_pool: Array[TarotCard] = [special_card]
	var deck = _make_test_deck([], [])
	var state = TarotStateScript.new()
	state.start_stage(deck, 1, special_pool)
	_assert_true("special_tarot_pool 拷贝后含 special_x", state.has_special_card("special_x"))
	var taken = state.take_special_card("special_x")
	_assert_true("take_special_card 返回 special_x 实例", taken != null and taken.card_id == "special_x")
	_assert_true("take 后 has_special_card 为 false", not state.has_special_card("special_x"))
	var special_y = TarotCardScript.new()
	special_y.card_id = "special_y"
	special_y.tags = PackedStringArray(["shop"])
	state.special_tarot_pool.append(special_y)
	var taken_y = state.take_special_card_by_tag("shop")
	_assert_true("take_special_card_by_tag 返回含 shop 的牌", taken_y != null and taken_y.card_id == "special_y")
	_assert_true("take_by_tag 后 special_pool 不再含", not state.has_special_card("special_y"))


# =========================================================
# Test 6: insert_card from hidden_cards
# =========================================================
func _test_insert_card_from_hidden() -> void:
	var deck = _make_test_deck([PackedStringArray(["m0"])], [])
	var hidden = TarotCardScript.new()
	hidden.card_id = "extra_hidden"
	hidden.display_name = "Hidden Extra"
	hidden.tags = PackedStringArray(["shop"])
	deck.hidden_cards.append(hidden)
	var run_config = RunConfigScript.new()
	run_config.stages.append(deck)
	run_config.special_tarot_pool.clear()
	var state = TarotStateScript.new()
	state.current_stage_index = 0
	state.start_stage(deck, 1, [])
	var effect = TarotManipulationEffectScript.new()
	effect.setup({
		"manipulation_type": "insert_card",
		"card_id_to_insert": "extra_hidden",
		"position": "top",
	})
	await effect.execute({ "tarot_state": state, "run_config": run_config, "source_card_id": "test" })
	_assert_eq("insert_card hidden 路径: 插入到顶", TarotState.card_id_of(state.deck_pending[state.deck_pending.size() - 1]), "extra_hidden")
	_assert_true("insert_card hidden 路径: hidden_cards 已移除", deck.get_hidden_card_by_id("extra_hidden") == null)
	_assert_true("取走的隐藏牌仍可按 id 查回（用于候选/路径显示）", deck.get_card_by_id("extra_hidden") != null)


# =========================================================
# Test 7: insert_card from special_pool (移除式)
# =========================================================
func _test_insert_card_from_special() -> void:
	var deck = _make_test_deck([PackedStringArray(["m0"])], [])
	var special = TarotCardScript.new()
	special.card_id = "special_hermit"
	special.display_name = "Special Hermit"
	special.tags = PackedStringArray(["shop"])
	var run_config = RunConfigScript.new()
	run_config.stages.append(deck)
	run_config.special_tarot_pool.append(special)
	var state = TarotStateScript.new()
	state.current_stage_index = 0
	state.start_stage(deck, 1, run_config.special_tarot_pool)
	_assert_eq("insert_special 前 pool 1 张", str(state.special_tarot_pool.size()), "1")
	var effect = TarotManipulationEffectScript.new()
	effect.setup({
		"manipulation_type": "insert_card",
		"card_id_to_insert": "special_hermit",
		"position": "bottom",
	})
	await effect.execute({ "tarot_state": state, "run_config": run_config, "source_card_id": "test" })
	_assert_eq("insert_card special 路径: 插入到底", TarotState.card_id_of(state.deck_pending[0]), "special_hermit")
	_assert_eq("insert_card special 保留（可重复使用）: pool 1 张", str(state.special_tarot_pool.size()), "1")


# =========================================================
# Test 8: delay_card
# =========================================================
func _test_delay_card() -> void:
	var deck = _make_test_deck([PackedStringArray(["m0"]), PackedStringArray(["m1"])], [])
	var state = TarotStateScript.new()
	state.start_stage(deck, 1, [])
	var start_card = state.reveal_next(deck)
	_assert_eq("delay 前翻的是 start", start_card.card_id if start_card else "", "start")
	var effect = TarotManipulationEffectScript.new()
	effect.setup({
		"manipulation_type": "delay_card",
		"delay_by": 2,
	})
	var run_config = RunConfigScript.new()
	run_config.stages.append(deck)
	await effect.execute({ "tarot_state": state, "run_config": run_config, "source_card_id": "test" })
	_assert_eq("delay_card 后 current_card_id 清空", state.current_card_id, "")
	_assert_eq("delay_card 后 deck_consuming 空", str(state.deck_consuming.size()), "0")
	_assert_eq("delay_card 后 deck_pending 长度", str(state.deck_pending.size()), "4")
	_assert_eq("delay_card 后 start 插入位置", TarotState.card_id_of(state.deck_pending[1]), "start")


# =========================================================
# Test 9: remove_by_tag
# =========================================================
func _test_remove_by_tag() -> void:
	var middle_tags = [
		PackedStringArray(["battle"]),
		PackedStringArray(["narrative"]),
		PackedStringArray(["battle"]),
	]
	var deck = _make_test_deck(middle_tags, [])
	var run_config = RunConfigScript.new()
	run_config.stages.append(deck)
	var state = TarotStateScript.new()
	state.start_stage(deck, 1, [])
	_assert_eq("remove_by_tag 前 deck_pending 总数", str(state.deck_pending.size()), "5")
	var effect = TarotManipulationEffectScript.new()
	effect.setup({
		"manipulation_type": "remove_by_tag",
		"tag": "battle",
		"scope": "remaining",
	})
	await effect.execute({ "tarot_state": state, "run_config": run_config, "source_card_id": "test" })
	_assert_eq("remove_by_tag 后 deck_pending 减 2 张", str(state.deck_pending.size()), "3")
	_assert_eq("discarded_in_stage 含 2 张", str(state.discarded_in_stage.size()), "2")
	_assert_true("start 仍在 deck_pending", _has(state.deck_pending, "start"))
	_assert_true("end 仍在 deck_pending", _has(state.deck_pending, "end"))


# =========================================================
# Test 10: fetch_by_tag
# =========================================================
func _test_fetch_by_tag() -> void:
	var middle_tags = [
		PackedStringArray(["shop"]),
		PackedStringArray(["battle"]),
		PackedStringArray(["shop"]),
	]
	var deck = _make_test_deck(middle_tags, [])
	var run_config = RunConfigScript.new()
	run_config.stages.append(deck)
	var state = TarotStateScript.new()
	state.start_stage(deck, 1, [])
	var effect = TarotManipulationEffectScript.new()
	effect.setup({
		"manipulation_type": "fetch_by_tag",
		"tag": "shop",
		"count": 1,
	})
	await effect.execute({ "tarot_state": state, "run_config": run_config, "source_card_id": "test" })
	var top = state.deck_pending[state.deck_pending.size() - 1]
	var tcid := TarotState.card_id_of(top)
	_assert_true("fetch_by_tag 后顶是含 shop 的牌", tcid == "m0" or tcid == "m2")


# =========================================================
# Test 11: choose_one_of_three (用 AutoChoiceProvider)
# =========================================================
func _test_choose_three() -> void:
	var auto_provider = AutoChoiceProviderScript.new()
	add_child(auto_provider)
	ChoiceService.install_provider(auto_provider)

	var deck = _make_test_deck(
		[PackedStringArray(["m"]), PackedStringArray(["m1"]), PackedStringArray(["m2"])],
		[]
	)
	var run_config = RunConfigScript.new()
	run_config.stages.append(deck)
	var state = TarotStateScript.new()
	state.start_stage(deck, 1, [])
	var effect = TarotManipulationEffectScript.new()
	effect.setup({
		"manipulation_type": "choose_one_of_three",
	})
	await effect.execute({ "tarot_state": state, "run_config": run_config, "source_card_id": "test" })
	# 初始 5 张, 弹 3 选 1 留 → 5-3+1=3
	_assert_eq("choose_one_of_three 后 deck_pending 长度", str(state.deck_pending.size()), "3")
	_assert_eq("choose_one_of_three 后 discarded_in_stage 长度", str(state.discarded_in_stage.size()), "2")
	ChoiceService.install_provider(null)
	auto_provider.queue_free()


# =========================================================
# Test 12: export_save / load_from_save 圆环
# =========================================================
func _test_save_load_cycle() -> void:
	var deck = _make_test_deck([PackedStringArray(["m0"]), PackedStringArray(["m1"])], [])
	var run_config = RunConfigScript.new()
	run_config.stages.append(deck)
	run_config.special_tarot_pool.clear()
	var state = TarotStateScript.new()
	state.current_stage_index = 0
	state.start_stage(deck, 42, [])
	state.reveal_next(deck)
	var save = state.export_save()
	var state2 = TarotStateScript.new()
	state2.load_from_save(save, run_config)
	_assert_eq("save_load: current_stage_index", str(state2.current_stage_index), str(state.current_stage_index))
	_assert_eq("save_load: deck_pending 长度", str(state2.deck_pending.size()), str(state.deck_pending.size()))
	_assert_eq("save_load: deck_consuming 长度", str(state2.deck_consuming.size()), str(state.deck_consuming.size()))
	_assert_eq("save_load: deck_revealed 长度", str(state2.deck_revealed.size()), str(state.deck_revealed.size()))
	_assert_eq("save_load: current_card_id", state2.current_card_id, state.current_card_id)


# =========================================================
# Test 13: discarded_in_stage 在 start_stage 时清空
# =========================================================
func _test_discarded_in_stage() -> void:
	var deck = _make_test_deck([PackedStringArray(["m"])], [])
	var state = TarotStateScript.new()
	state.discarded_in_stage.append("old_card")
	state.start_stage(deck, 1, [])
	_assert_eq("start_stage 后 discarded_in_stage 清空", str(state.discarded_in_stage.size()), "0")


# =========================================================
# 断言辅助
# =========================================================
func _assert_eq(label: String, actual: Variant, expected: Variant) -> void:
	if str(actual) == str(expected):
		Log.d("  PASS %s" % label)
		return
	Log.d("  FAIL %s: expected=%s, actual=%s" % [label, expected, actual])
	_failures += 1


func _assert_true(label: String, cond: bool) -> void:
	if cond:
		Log.d("  PASS %s" % label)
		return
	Log.d("  FAIL %s: 期望 true 实际 false" % label)
	_failures += 1


func _has(arr: Array, card_id: String) -> bool:
	for h in arr:
		if TarotState.card_id_of(str(h)) == card_id:
			return true
	return false


func _find_pos(arr: Array, card_id: String) -> int:
	for i in range(arr.size()):
		if TarotState.card_id_of(str(arr[i])) == card_id:
			return i
	return -1
