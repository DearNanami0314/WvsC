extends Node

# =========================================================
# 塔罗效果原语单元测试 (Demo 1.4 P2)
# 验证 TarotEffectExecutor 的 9 个基础原语：
#   insert_card / remove_cards / delay_cards / skip_cards / heal
#   wheel_of_fortune / random_encounter / gain_gold / add_flag
# 用法：godot --headless --path . res://tests/test_tarot_primitive.tscn
# =========================================================

const TarotStateScript := preload("res://Core/Tarot/tarot_state.gd")
const TarotCardScript := preload("res://CustomResources/tarot_card.gd")
const TarotDeckScript := preload("res://CustomResources/tarot_deck.gd")
const TarotEffectConfigScript := preload("res://CustomResources/tarot_effect_config.gd")
const TarotEffectExecutorScript := preload("res://Core/Tarot/tarot_effect_executor.gd")
const CharacterStatsScript := preload("res://Core/Character/character_stats.gd")
const RunConfigScript := preload("res://CustomResources/run_config.gd")

var _failures := 0


func _make_deck(tags: Array):
	var deck = TarotDeckScript.new()
	deck.deck_id = "prim_test"
	var start_card = TarotCardScript.new()
	start_card.card_id = "start"
	start_card.is_stage_start = true
	start_card.tags = PackedStringArray(["narrative"])
	deck.cards.append(start_card)
	for i in range(tags.size()):
		var c = TarotCardScript.new()
		c.card_id = "m%d" % i
		c.tags = PackedStringArray(tags[i])
		deck.cards.append(c)
	var end_card = TarotCardScript.new()
	end_card.card_id = "end"
	end_card.is_stage_end = true
	end_card.tags = PackedStringArray(["boss"])
	deck.cards.append(end_card)
	return deck


func _make_effect(effect_type: String, params: Dictionary):
	var cfg = TarotEffectConfigScript.new()
	cfg.effect_type = effect_type
	cfg.params = params
	return cfg


func _ctx(state, stats, run_config = null):
	return {"tarot_state": state, "run_config": run_config, "character_stats": stats, "source_card_id": "test"}


func _make_run_config(deck):
	var rc = RunConfigScript.new()
	rc.run_id = "prim_test_run"
	rc.stages.append(deck)
	return rc


func _ready() -> void:
	Log.d("[test_tarot_primitive] ====== START ======")
	_failures = 0
	var executor = TarotEffectExecutorScript.new()

	_test_insert_card(executor)
	_test_remove_cards(executor)
	_test_skip_cards(executor)
	_test_skip_protects_story(executor)
	_test_delay_cards(executor)
	_test_copy_cards(executor)
	_test_reshuffle(executor)
	_test_heal(executor)
	_test_gold_flag(executor)
	_test_wheel(executor)
	_test_random_encounter(executor)
	_test_effect_cards()

	Log.d("[test_tarot_primitive] ====== END ======")
	if _failures > 0:
		Log.d("[test_tarot_primitive] FAIL: %d cases" % _failures)
		get_tree().quit(1)
	else:
		Log.d("[test_tarot_primitive] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _test_insert_card(executor) -> void:
	var deck = _make_deck([PackedStringArray(["shop"])])
	var state = TarotStateScript.new()
	state.start_stage(deck, 11, [])
	var special = TarotCardScript.new()
	special.card_id = "special_x"
	state.special_tarot_pool.append(special)
	var stats = CharacterStatsScript.new()
	var res = executor.execute(_make_effect("insert_card", {"card_id": "special_x", "position": "top"}), _ctx(state, stats))
	_assert_true("insert_card ok", bool(res.get("ok", false)))
	_assert_eq("insert_card 置顶", TarotState.card_id_of(state.deck_pending[state.deck_pending.size() - 1]), "special_x")
	_assert_true("special pool 保留（可重复使用）", state.has_special_card("special_x"))


func _test_remove_cards(executor) -> void:
	var deck = _make_deck([PackedStringArray(["battle"]), PackedStringArray(["shop"])])
	var state = TarotStateScript.new()
	state.start_stage(deck, 22, [])
	var rc = _make_run_config(deck)
	var before: int = state.deck_pending.size()
	var res = executor.execute(_make_effect("remove_cards", {"tag": "battle"}), _ctx(state, CharacterStatsScript.new(), rc))
	_assert_true("remove_cards ok", bool(res.get("ok", false)))
	_assert_eq("remove_cards 减 1", str(state.deck_pending.size()), str(before - 1))
	_assert_true("discarded_in_stage 含被删牌", state.discarded_in_stage.size() == 1)


func _test_skip_cards(executor) -> void:
	var deck = _make_deck([PackedStringArray(["a"]), PackedStringArray(["b"]), PackedStringArray(["c"])])
	var state = TarotStateScript.new()
	state.start_stage(deck, 33, [])
	var rc = _make_run_config(deck)
	# 手动布置：顶=末尾；end 在底（受保护）
	_fill(state.deck_pending, ["end", "m0", "m1", "m2"])
	var res = executor.execute(_make_effect("skip_cards", {"count": 2}), _ctx(state, CharacterStatsScript.new(), rc))
	_assert_true("skip_cards ok", bool(res.get("ok", false)))
	_assert_eq("skip_cards 返回 2 张", str(res.get("skipped", []).size()), "2")
	_assert_eq("skip_cards 剩余 2 张", str(state.deck_pending.size()), "2")
	_assert_true("end 未被跳过", "end" in state.deck_pending)


func _test_skip_protects_story(executor) -> void:
	var deck = _make_deck([PackedStringArray(["a"]), PackedStringArray(["b"]), PackedStringArray(["c"])])
	for c in deck.cards:
		if c != null and c.card_id == "m0":
			c.is_story = true
	var state = TarotStateScript.new()
	state.start_stage(deck, 5, [])
	var rc = _make_run_config(deck)
	_fill(state.deck_pending, ["end", "m1", "m0"])   # 顶=m0（剧情牌）
	var res = executor.execute(_make_effect("skip_cards", {"count": 3}), _ctx(state, CharacterStatsScript.new(), rc))
	_assert_eq("仅跳过非剧情牌(m1)", str(res.get("skipped", []).size()), "1")
	_assert_true("剧情牌 m0 未被跳过", "m0" in state.deck_pending)
	_assert_true("非剧情牌 m1 已被跳过", not ("m1" in state.deck_pending))
	_assert_true("end 未被跳过", "end" in state.deck_pending)


func _test_copy_cards(executor) -> void:
	var deck = _make_deck([PackedStringArray(["a"]), PackedStringArray(["b"])])
	var state = TarotStateScript.new()
	state.start_stage(deck, 9, [])
	var rc = _make_run_config(deck)
	var res = executor.execute(_make_effect("copy_cards", {"card_ids_to_copy": ["m0"], "position": "top"}), _ctx(state, CharacterStatsScript.new(), rc))
	_assert_true("copy_cards ok", bool(res.get("ok", false)))
	_assert_eq("copy_cards 置顶", TarotState.card_id_of(state.deck_pending[state.deck_pending.size() - 1]), "m0")


func _test_reshuffle(executor) -> void:
	var deck = _make_deck([PackedStringArray(["a"]), PackedStringArray(["b"])])
	var state = TarotStateScript.new()
	state.start_stage(deck, 11, [])
	var rc = _make_run_config(deck)
	_fill(state.path_slots, ["m0", "m1", "stage_junk"])   # 最后一张视为当前牌
	var res = executor.execute(_make_effect("reshuffle_revealed", {"count": 2}), _ctx(state, CharacterStatsScript.new(), rc))
	_assert_true("reshuffle ok", bool(res.get("ok", false)))
	_assert_true("m0 回到牌堆", "m0" in state.deck_pending)
	_assert_true("m1 回到牌堆", "m1" in state.deck_pending)
	_assert_true("当前牌未被重洗", "stage_junk" in state.path_slots)


func _test_effect_cards() -> void:
	var paths := [
		"res://Data/Tarot/stage1_abyss_whispers/cards/card_chariot.tres",
		"res://Data/Tarot/stage1_abyss_whispers/cards/card_judgment.tres",
		"res://Data/Tarot/stage1_abyss_whispers/cards/card_hanged.tres",
		"res://Data/Tarot/stage1_abyss_whispers/cards/card_wheel.tres",
	]
	for path in paths:
		var card = load(path)
		_assert_true("%s 是效果牌" % path.get_file(),
			card != null and card.is_effect_card() and card.tarot_effect != null)


func _test_delay_cards(executor) -> void:
	var deck = _make_deck([PackedStringArray(["a"]), PackedStringArray(["b"])])
	var state = TarotStateScript.new()
	state.start_stage(deck, 44, [])
	state.draw_choices(true)
	var target: String = state.current_choices[0]
	var res = executor.execute(_make_effect("delay_cards", {"card_ids": [target], "count": 2}), _ctx(state, CharacterStatsScript.new()))
	_assert_true("delay_cards ok", bool(res.get("ok", false)))
	_assert_true("delay_cards 从候选移除", not state.current_choices.has(target))
	_assert_true("delay_cards 回到 deck_pending", target in state.deck_pending)


func _test_heal(executor) -> void:
	var deck = _make_deck([PackedStringArray(["a"])])
	var state = TarotStateScript.new()
	state.start_stage(deck, 55, [])
	var stats = CharacterStatsScript.new()
	stats.discard_pile = ["c1", "c2", "c3"]
	stats.draw_pile = []
	var res = executor.execute(_make_effect("heal", {"amount": 2}), _ctx(state, stats))
	_assert_true("heal ok", bool(res.get("ok", false)))
	_assert_eq("heal draw_pile", str(stats.draw_pile.size()), "2")
	_assert_eq("heal discard_pile", str(stats.discard_pile.size()), "1")


func _test_gold_flag(executor) -> void:
	var deck = _make_deck([PackedStringArray(["a"])])
	var state = TarotStateScript.new()
	state.start_stage(deck, 66, [])
	var stats = CharacterStatsScript.new()
	stats.gold = 0
	executor.execute(_make_effect("gain_gold", {"amount": 7}), _ctx(state, stats))
	_assert_eq("gain_gold", str(stats.gold), "7")
	executor.execute(_make_effect("add_flag", {"flag": "test_flag"}), _ctx(state, stats))
	_assert_true("add_flag", stats.has_flag("test_flag"))


func _test_wheel(executor) -> void:
	var deck = _make_deck([PackedStringArray(["a"]), PackedStringArray(["b"]), PackedStringArray(["c"]), PackedStringArray(["d"])])
	var state = TarotStateScript.new()
	state.start_stage(deck, 77, [])
	var res = executor.execute(_make_effect("wheel_of_fortune", {}), _ctx(state, CharacterStatsScript.new()))
	_assert_eq("wheel needs_ui", str(res.get("needs_ui", "")), "wheel_of_fortune")
	var candidates: Array = res.get("ui_data", {}).get("candidates", [])
	_assert_eq("wheel 3 候选", str(candidates.size()), "3")
	var chosen: String = str(candidates[0])
	executor.apply_wheel_choice(state, candidates, chosen)
	_assert_eq("wheel 选中置顶", state.deck_pending[state.deck_pending.size() - 1], chosen)


func _test_random_encounter(executor) -> void:
	var deck = _make_deck([PackedStringArray(["a"])])
	var state = TarotStateScript.new()
	state.start_stage(deck, 88, [])
	var ev = TarotCardScript.new()
	ev.card_id = "random_ev"
	ev.tags = PackedStringArray(["event"])
	state.special_tarot_pool.append(ev)
	var res = executor.execute(_make_effect("random_encounter", {"pool_tag": "event", "count": 1}), _ctx(state, CharacterStatsScript.new()))
	_assert_true("random_encounter ok", bool(res.get("ok", false)))
	_assert_true("random_encounter 插入", _has(state.deck_pending, "random_ev"))


# =========================================================
# 断言辅助
# =========================================================
func _fill(arr: Array, ids: Array) -> void:
	arr.clear()
	for id in ids:
		arr.append(str(id))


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


func _has(arr: Array, card_id: String) -> bool:
	for h in arr:
		if TarotState.card_id_of(str(h)) == card_id:
			return true
	return false
