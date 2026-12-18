extends Node

const SkillResolverScript := preload("res://Core/Resolver/skill_resolver.gd")
const PatternTypesScript := preload("res://Core/Pattern/pattern_types.gd")
const CardDataScript := preload("res://CustomResources/card_data.gd")


func _ready() -> void:
	Log.d("[test_skill_resolver_chain] ====== 开始 ======")

	var resolver = SkillResolverScript.new()
	var failures = 0

	# 技能表来自角色（Merlin 的 10 个槽位），不再有全局默认表
	var merlin: CharacterData = load("res://Data/merlin.tres")
	var slot_map := merlin.get_skill_slot_map()
	failures += _assert_eq_int("Merlin 技能槽位数", slot_map.size(), 10)
	resolver.configure(slot_map)
	var expected_straight: Skill = slot_map["STRAIGHT"]

	var preview_skill: Skill = resolver.get_skill_for_pattern(PatternTypesScript.Type.STRAIGHT)
	failures += _assert_text("预览 API 返回顺子技能名", preview_skill.skill_name, expected_straight.skill_name)

	var single_result: Array = await resolver.resolve_played_cards([
		_make_card(7, CardDataScript.Suit.SPADE),
	], PatternTypesScript.Type.SINGLE, {})
	failures += _assert_damage("单张技能伤害", single_result, 1)
	failures += _assert_effect_count("单张技能效果数量", single_result, 1)

	var pair_result: Array = await resolver.resolve_played_cards([
		_make_card(9, CardDataScript.Suit.HEART),
		_make_card(9, CardDataScript.Suit.CLUB),
	], PatternTypesScript.Type.PAIR, {})
	failures += _assert_damage("对子技能伤害", pair_result, 0)
	failures += _assert_effect_count("对子技能效果数量", pair_result, 2)

	var triple_result: Array = await resolver.resolve_played_cards([
		_make_card(12, CardDataScript.Suit.SPADE),
		_make_card(12, CardDataScript.Suit.HEART),
		_make_card(12, CardDataScript.Suit.DIAMOND),
	], PatternTypesScript.Type.THREE_OF_A_KIND, {})
	failures += _assert_damage("三条技能伤害", triple_result, 6)
	failures += _assert_effect_count("三条技能效果数量", triple_result, 1)

	var straight_result: Array = await resolver.resolve_played_cards([
		_make_card(3, CardDataScript.Suit.SPADE),
		_make_card(4, CardDataScript.Suit.HEART),
		_make_card(5, CardDataScript.Suit.CLUB),
		_make_card(6, CardDataScript.Suit.DIAMOND),
		_make_card(7, CardDataScript.Suit.SPADE),
	], PatternTypesScript.Type.STRAIGHT, {})
	failures += _assert_damage("顺子技能伤害", straight_result, 10)
	failures += _assert_effect_count("顺子技能效果数量", straight_result, 1)

	var flush_result: Array = await resolver.resolve_played_cards([
		_make_card(2, CardDataScript.Suit.SPADE),
		_make_card(5, CardDataScript.Suit.SPADE),
		_make_card(8, CardDataScript.Suit.SPADE),
		_make_card(10, CardDataScript.Suit.SPADE),
		_make_card(13, CardDataScript.Suit.SPADE),
	], PatternTypesScript.Type.FLUSH, {})
	failures += _assert_damage("同花技能伤害", flush_result, 0)
	failures += _assert_effect_count("同花技能效果数量", flush_result, 2)

	var full_house_result: Array = await resolver.resolve_played_cards([
		_make_card(7, CardDataScript.Suit.SPADE),
		_make_card(7, CardDataScript.Suit.HEART),
		_make_card(7, CardDataScript.Suit.CLUB),
		_make_card(4, CardDataScript.Suit.DIAMOND),
		_make_card(4, CardDataScript.Suit.SPADE),
	], PatternTypesScript.Type.FULL_HOUSE, {})
	failures += _assert_damage("葫芦技能伤害", full_house_result, 12)
	failures += _assert_effect_count("葫芦技能效果数量", full_house_result, 1)

	var four_kind_result: Array = await resolver.resolve_played_cards([
		_make_card(8, CardDataScript.Suit.SPADE),
		_make_card(8, CardDataScript.Suit.HEART),
		_make_card(8, CardDataScript.Suit.CLUB),
		_make_card(8, CardDataScript.Suit.DIAMOND),
	], PatternTypesScript.Type.FOUR_OF_A_KIND, {})
	failures += _assert_damage("四条技能伤害", four_kind_result, 15)
	failures += _assert_effect_count("四条技能效果数量", four_kind_result, 1)

	# 未配置槽位时只会得到 Unknown Skill（验证"角色决定技能"而非全局表）
	var empty_resolver = SkillResolverScript.new()
	empty_resolver.configure({})
	var empty_skill: Skill = empty_resolver.get_skill_for_pattern(PatternTypesScript.Type.STRAIGHT)
	failures += _assert_text("空槽位表回退 Unknown Skill", empty_skill.id, "unknown_skill")

	if failures > 0:
		Log.d("[test_skill_resolver_chain] FAIL: %d case(s) failed" % failures)
		get_tree().quit(1)
		return

	Log.d("[test_skill_resolver_chain] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _make_card(rank: int, suit: int) -> CardData:
	var card := CardDataScript.new()
	card.rank = rank
	card.suit = suit
	card.id = "%d_%d" % [suit, rank]
	return card


func _assert_damage(label: String, results: Array, expected_damage: int) -> int:
	if results.is_empty():
		Log.d("  ✗ %s: results is empty" % label)
		return 1

	var actual_damage = int(results[0].get("damage", -1))
	if actual_damage == expected_damage:
		Log.d("  ✓ %s" % label)
		return 0

	Log.d("  ✗ %s: expected=%d, actual=%d" % [label, expected_damage, actual_damage])
	return 1


func _assert_effect_count(label: String, results: Array, expected_count: int) -> int:
	if results.is_empty():
		Log.d("  ✗ %s: results is empty" % label)
		return 1

	var effects: Array = results[0].get("effects", [])
	if effects.size() == expected_count:
		Log.d("  ✓ %s" % label)
		return 0

	Log.d("  ✗ %s: expected=%d, actual=%d" % [label, expected_count, effects.size()])
	return 1


func _assert_text(label: String, actual: String, expected: String) -> int:
	if actual == expected:
		Log.d("  ✓ %s" % label)
		return 0

	Log.d("  ✗ %s: expected=%s, actual=%s" % [label, expected, actual])
	return 1


func _assert_eq_int(label: String, actual: int, expected: int) -> int:
	if actual == expected:
		Log.d("  ✓ %s" % label)
		return 0

	Log.d("  ✗ %s: expected=%d, actual=%d" % [label, expected, actual])
	return 1


func _assert_true(label: String, condition: bool) -> int:
	if condition:
		Log.d("  ✓ %s" % label)
		return 0

	Log.d("  ✗ %s" % label)
	return 1
