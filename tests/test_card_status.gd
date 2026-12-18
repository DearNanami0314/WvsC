extends Node

# =========================================================
# 卡牌状态系统回归测试 (Demo 1.8-P2)
# 覆盖：数据、施加/刷新、四档持续时间、锁定牌型过滤、
#       打出时效果、手牌持有效果、污染迁移、存档往返
# =========================================================

const CardStatusServiceScript := preload("res://Core/Cards/card_status_service.gd")
const CardTransformScript := preload("res://Core/Cards/card_transform.gd")
const PatternEngineScript := preload("res://Core/Pattern/pattern_engine.gd")
const DeckManagerScript := preload("res://Deck/deck_manager.gd")
const HandManagerScript := preload("res://Deck/hand_manager.gd")
const StatusComponentScript := preload("res://Core/Status/status_component.gd")
const BlockComponentScript := preload("res://Core/Components/block_component.gd")
const EffectStackScript := preload("res://Core/Resolver/effect_stack.gd")
const APPLY_CARD_STATUS_EFFECT := preload("res://Core/Effects/apply_card_status_effect.gd")
const CLEANSE_CARD_STATUS_EFFECT := preload("res://Core/Effects/cleanse_card_status_effect.gd")

const REGISTRY := preload("res://Generated/card_status_registry.gd")
const ENEMY_SKILL_REGISTRY := preload("res://Generated/enemy_skill_registry.gd")
const SPADES_A := preload("res://Data/Cards/spades_a.tres")

var _failures := 0


class StubPlayer:
	extends Node

	var deck_manager = null
	var hand_manager = null
	var character_stats = null
	var effect_stack = null
	var drawn := 0

	func get_effect_stack():
		return effect_stack

	func draw_cards(amount: int) -> void:
		drawn += amount


func _ready() -> void:
	Log.d("[test_card_status] ====== START ======")
	_test_registry()
	_test_blockade_extra_discard()
	_test_capsule_touch()
	_test_apply_and_expire()
	_test_durations()
	_test_play_blocked_pattern()
	await _test_on_play_effects()
	await _test_while_held()
	await _test_effects()
	_test_corrupted_migration()

	Log.d("[test_card_status] ====== END ======")
	if _failures > 0:
		Log.d("[test_card_status] FAIL: %d case(s)" % _failures)
		get_tree().quit(1)
		return
	Log.d("[test_card_status] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


# =========================================================
# 数据
# =========================================================

func _test_registry() -> void:
	_assert_true("卡牌状态已扩充（>=9）", REGISTRY.all_entries().size() >= 9)
	for id in ["corrupted", "cursed_lock", "painful", "brittle", "blessed", "nourishing", "insight", "blockade", "stitched"]:
		_assert_true("状态存在: %s" % id, REGISTRY.get_entry(id) != null)
	var corrupted = REGISTRY.get_entry("corrupted")
	_assert_eq("污染默认时长", str(corrupted.duration_default), "until_turn_end")
	var locked = REGISTRY.get_entry("cursed_lock")
	_assert_true("封印标记 play_blocked", bool(locked.play_blocked))
	var blockade = REGISTRY.get_entry("blockade")
	_assert_true("封锁不是无法打出", not bool(blockade.play_blocked))
	_assert_true("封锁要求额外弃牌", bool(blockade.extra_discard_on_play))


func _test_blockade_extra_discard() -> void:
	var p := _make_player(false)
	var played = _card()
	var other = _card()
	p.hm.add_card(played)
	p.hm.add_card(other)
	CardStatusServiceScript.apply(played, REGISTRY.get_entry("blockade"))
	_assert_true("封锁牌需要额外弃牌", CardStatusServiceScript.requires_extra_discard_on_play(played))
	_assert_true("排除打出牌后仍可额外弃牌", p.hm.discard_one_random_excluding([played], "test"))
	_assert_eq("只弃了另一张", str(p.hm.cards), str([played]))


# =========================================================
# 施加 / 过期
# =========================================================

func _test_capsule_touch() -> void:
	var skill = ENEMY_SKILL_REGISTRY.get_entry("capsule_touch")
	_assert_true("?????", skill != null)
	if skill == null:
		return
	_assert_eq("技能名称", skill.skill_name, "囊触")
	_assert_eq("????", skill.pattern_type, 1)
	_assert_eq("????", skill.target_type, 2)
	_assert_eq("?????", skill.effects.size(), 2)
	var dmg = skill.effects[0]
	_assert_eq("??????", dmg.effect_script_path, "res://Core/Effects/player_damage_effect.gd")
	_assert_eq("?????", dmg.params.get("amount", 0), 1)
	var status = skill.effects[1]
	_assert_eq("??????", status.effect_script_path, "res://Core/Effects/apply_card_status_effect.gd")
	_assert_eq("??????", status.params.get("status_id", ""), "blockade")
	_assert_eq("??????", status.params.get("source", ""), "hand")
	_assert_eq("????", status.params.get("pick", ""), "random")
	_assert_eq("????", status.params.get("count", 0), 1)


func _test_apply_and_expire() -> void:
	var card = _card()
	var blessed = REGISTRY.get_entry("blessed")
	_assert_true("施加祝福", CardStatusServiceScript.apply(card, blessed))
	_assert_true("拥有祝福", card.has_card_status("blessed"))
	_assert_eq("状态标签", str(card.get_status_labels()), "[\"祝福\"]")

	# Refresh：重复施加不叠层
	CardStatusServiceScript.apply(card, blessed)
	var st = card.get_card_status("blessed")
	_assert_eq("Refresh 不叠层", str(st.stacks), "1")

	_assert_true("移除祝福", CardStatusServiceScript.remove(card, "blessed"))
	_assert_true("移除后不存在", not card.has_card_status("blessed"))


func _test_durations() -> void:
	# until_discard
	var c1 = _card()
	CardStatusServiceScript.apply(c1, REGISTRY.get_entry("blessed"), CardTransformScript.Duration.UNTIL_DISCARD)
	var dm = DeckManagerScript.new()
	add_child(dm)
	dm.discard_card(c1, "test")
	_assert_true("until_discard 弃牌后过期", not c1.has_card_status("blessed"))
	dm.free()

	# end_of_battle
	var c2 = _card()
	CardStatusServiceScript.apply(c2, REGISTRY.get_entry("blessed"), CardTransformScript.Duration.END_OF_BATTLE)
	CardStatusServiceScript.expire_card(c2, CardTransformScript.Duration.END_OF_BATTLE)
	_assert_true("end_of_battle 过期", not c2.has_card_status("blessed"))

	# until_rest
	var c3 = _card()
	CardStatusServiceScript.apply(c3, REGISTRY.get_entry("blessed"), CardTransformScript.Duration.UNTIL_REST)
	var stats = CharacterStats.new()
	stats.draw_pile.append(c3)
	stats.on_rest()
	_assert_true("until_rest 休息后过期", not c3.has_card_status("blessed"))

	# permanent
	var c4 = _card()
	CardStatusServiceScript.apply(c4, REGISTRY.get_entry("blessed"), CardTransformScript.Duration.PERMANENT)
	CardStatusServiceScript.expire_card(c4, CardTransformScript.Duration.UNTIL_DISCARD)
	CardStatusServiceScript.expire_card(c4, CardTransformScript.Duration.END_OF_BATTLE)
	CardStatusServiceScript.expire_card(c4, CardTransformScript.Duration.UNTIL_REST)
	_assert_true("permanent 保留", c4.has_card_status("blessed"))


# =========================================================
# 锁定 / 牌型过滤
# =========================================================

func _test_play_blocked_pattern() -> void:
	var a = _card(0, 1)
	var b = _card(0, 1)
	var engine = PatternEngineScript.new()
	_assert_true("未锁定时是对子", engine.detect([a, b]) == PatternTypes.Type.PAIR)

	CardStatusServiceScript.apply(a, REGISTRY.get_entry("cursed_lock"))
	_assert_true("锁定时 is_play_blocked", a.is_play_blocked())
	_assert_true("锁定牌视为不存在（剩单张）", engine.detect([a, b]) == PatternTypes.Type.SINGLE)
	_assert_eq("候选牌型数量", str(engine.detect_all([a, b]).size()), "1")


# =========================================================
# 打出时效果
# =========================================================

func _test_on_play_effects() -> void:
	var p := _make_player(true)
	p.bc.add_block(5)

	# 刺痛：自伤 1，被护甲抵挡
	var c1 = _card()
	CardStatusServiceScript.apply(c1, REGISTRY.get_entry("painful"))
	var ctx1 = _context(p, c1)
	await CardStatusServiceScript.trigger_on_play([c1], ctx1)
	_assert_eq("自伤被护甲抵挡", str(p.bc.current_block), "4")

	# 祝福：护甲 +1
	var c2 = _card()
	CardStatusServiceScript.apply(c2, REGISTRY.get_entry("blessed"))
	var ctx2 = _context(p, c2)
	await CardStatusServiceScript.trigger_on_play([c2], ctx2)
	_assert_eq("打出时护甲 +1", str(p.bc.current_block), "5")

	# 洞见：摸 1 张
	var c3 = _card()
	CardStatusServiceScript.apply(c3, REGISTRY.get_entry("insight"))
	var ctx3 = _context(p, c3)
	await CardStatusServiceScript.trigger_on_play([c3], ctx3)
	_assert_eq("打出时摸 1 张", str(p.player.drawn), "1")

	# 滋养：回收 1 张（弃牌堆 → 抽牌堆）
	var c4 = _card()
	CardStatusServiceScript.apply(c4, REGISTRY.get_entry("nourishing"))
	p.dm.draw_pile.clear()
	p.dm.discard_pile.append(_card())
	var before_draw: int = p.dm.draw_pile.size()
	var ctx4 = _context(p, c4)
	await CardStatusServiceScript.trigger_on_play([c4], ctx4)
	_assert_eq("打出时回收 1 张", str(p.dm.draw_pile.size() - before_draw), "1")
	_cleanup_player(p)


# =========================================================
# 手牌持有效果
# =========================================================

func _test_while_held() -> void:
	var p := _make_player(false)
	var card = _card()
	CardStatusServiceScript.apply(card, REGISTRY.get_entry("brittle"))
	p.hm.add_card(card)

	await CardStatusServiceScript.refresh_while_held_hand(p.player)
	_assert_eq("持有时获得易伤", str(p.sc.get_status_stacks("vulnerable")), "1")

	p.hm.remove_card(card)
	await CardStatusServiceScript.refresh_while_held_hand(p.player)
	_assert_eq("离开手牌后易伤移除", str(p.sc.get_status_stacks("vulnerable")), "0")
	_cleanup_player(p)


# =========================================================
# 施加/驱散效果
# =========================================================

func _test_effects() -> void:
	var p := _make_player(false)
	var card = _card()
	p.hm.add_card(card)
	var ctx = _context(p, card)
	ctx["cards"] = []

	var apply_effect = APPLY_CARD_STATUS_EFFECT.new()
	apply_effect.setup({"status_id": "blessed", "source": "hand", "pick": "all", "count": 1})
	p.stack.push(apply_effect, ctx)
	await p.stack.resolve_all()
	_assert_true("apply_card_status 效果", card.has_card_status("blessed"))

	var cleanse_effect = CLEANSE_CARD_STATUS_EFFECT.new()
	cleanse_effect.setup({"source": "hand", "pick": "all", "count": 99, "disposition": "all"})
	p.stack.push(cleanse_effect, ctx)
	await p.stack.resolve_all()
	_assert_true("cleanse_card_status 效果", not card.has_card_status("blessed"))

	_cleanup_player(p)


# =========================================================
# 污染迁移
# =========================================================
func _test_corrupted_migration() -> void:
	var card = _card()
	card.corrupted = true
	_assert_true("corrupted 属性写入状态", card.has_card_status("corrupted"))
	var st = card.get_card_status("corrupted")
	_assert_eq("污染时长 until_turn_end", str(st.duration), str(CardTransformScript.Duration.UNTIL_TURN_END))

	CardStatusServiceScript.expire_card(card, CardTransformScript.Duration.UNTIL_TURN_END)
	_assert_true("回合结束净化污染", not card.corrupted)

	# 存档往返
	card.corrupted = true
	var raw = card.serialize_statuses()
	var restored = _card()
	restored.deserialize_statuses(raw)
	_assert_true("存档往返保留污染", restored.corrupted)


# =========================================================
# 装配
# =========================================================

func _make_player(with_block: bool) -> Dictionary:
	var player := StubPlayer.new()
	player.name = "Player"
	add_child(player)

	var dm = DeckManagerScript.new()
	dm.name = "DeckManager"
	player.add_child(dm)
	var hm = HandManagerScript.new()
	hm.name = "HandManager"
	player.add_child(hm)
	hm.setup(dm)

	var stack = EffectStackScript.new()
	player.deck_manager = dm
	player.hand_manager = hm
	player.effect_stack = stack

	var sc = StatusComponentScript.new()
	sc.name = "StatusComponent"
	player.add_child(sc)
	sc.setup(stack, player, dm, Phase.Side.PLAYER)

	var bc = null
	if with_block:
		bc = BlockComponentScript.new()
		bc.name = "BlockComponent"
		player.add_child(bc)

	return {"player": player, "dm": dm, "hm": hm, "stack": stack, "sc": sc, "bc": bc}


func _context(p: Dictionary, card) -> Dictionary:
	return {
		"player_controller": p.player,
		"deck_manager": p.dm,
		"hand_manager": p.hm,
		"effect_stack": p.stack,
		"character_stats": null,
		"cards": [card],
	}


func _cleanup_player(p: Dictionary) -> void:
	if p.get("player") != null:
		p.player.free()


func _card(suit: int = 0, rank: int = 1) -> CardInstance:
	var inst = CardInstance.from_template(SPADES_A)
	inst.suit = suit as CardData.Suit
	inst.rank = rank
	return inst


# =========================================================
# 断言
# =========================================================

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
