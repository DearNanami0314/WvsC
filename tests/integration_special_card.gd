extends Node

# =========================================================
# 特殊牌三钩子集成测试 (Demo 0.7)
# 钩子1 持有型(create_effects) / 钩子2 被动型(同栈) / 钩子3 主动型(数据)
# 用法: godot --headless --path . res://tests/integration_special_card.tscn
# =========================================================

const CardDataScript := preload("res://CustomResources/card_data.gd")
const CardSpecialScript := preload("res://Core/Cards/card_special_data.gd")
const EffectSeqScript := preload("res://Core/Cards/effect_sequence.gd")
const ConfigEffectScript := preload("res://CustomResources/configured_effect.gd")
const SkillResolverScript := preload("res://Core/Resolver/skill_resolver.gd")
const PatternTypesScript := preload("res://Core/Pattern/pattern_types.gd")
const EffectStackScript := preload("res://Core/Resolver/effect_stack.gd")
const DeckManagerScript := preload("res://Deck/deck_manager.gd")
const MERLIN := preload("res://Data/merlin.tres")

var _draw_called := 0


func _ready() -> void:
	Log.d("[integration_special_card] ====== START ======")
	var failures := 0

	# === 数据资源自检 ===
	var draw_cfg := ConfigEffectScript.new()
	draw_cfg.effect_script_path = "res://Core/Effects/draw_effect.gd"
	draw_cfg.params = {"amount": 1}
	var seq := EffectSeqScript.new()
	seq.effects = [draw_cfg]
	failures += _assert("EffectSequence.create_effects 返回1效果", seq.create_effects().size() == 1)

	var sp := CardSpecialScript.new()
	sp.trigger_sequence = seq
	sp.trigger_timing = CardSpecialData.TriggerTiming.AFTER_PATTERN
	failures += _assert("has_trigger=true", sp.has_trigger())
	failures += _assert("has_hold=false", not sp.has_hold())
	failures += _assert("has_active=false", not sp.has_active())

	# === 钩子2 被动型: 对子里含一张被动牌(组牌抽1) ===
	Log.d("--- 钩子2: 被动型(组牌抽1) ---")
	_draw_called = 0
	var deck := DeckManagerScript.new(); add_child(deck)
	for i in range(3):
		deck.draw_pile.append(_make_card(2, CardData.Suit.HEART))
	BattleAPI.register_deck_manager(deck)
	BattleAPI.register_player_controller(self)

	var c5a := _make_card(5, CardData.Suit.SPADE)
	var c5b := _make_card(5, CardData.Suit.CLUB)
	c5b.card_type = CardData.CardType.PASSIVE_TRIGGER
	c5b.special = sp

	var resolver = SkillResolverScript.new()
	# 当前技能表来自角色槽位；不注入时对子主技能为空，被动抽牌断言会失真
	resolver.configure(MERLIN.get_skill_slot_map())
	var ctx := {"source": "test", "player_controller": self, "deck_manager": deck}
	await resolver.resolve_played_cards([c5a, c5b], PatternTypesScript.Type.PAIR, ctx)
	# 主技能来自梅林 PAIR 槽位：heal(6)+draw(1)；
	# 被动牌的 trigger draw(1) 压入同栈并执行 → 期望 draw_cards 共 2 次
	failures += _assert("被动抽牌触发(draw_cards 共 2 次 = 主 1 + 被动 1)", _draw_called == 2)

	# === 钩子2 否定: 单张不触发被动 ===
	Log.d("--- 钩子2否定: 单张不触发被动 ---")
	_draw_called = 0
	var single := _make_card(5, CardData.Suit.CLUB)
	single.card_type = CardData.CardType.PASSIVE_TRIGGER
	single.special = sp
	await resolver.resolve_played_cards([single], PatternTypesScript.Type.SINGLE, ctx)
	failures += _assert("单张不触发被动抽牌", _draw_called == 0)

	# === 钩子1 持有型: hold_sequence.create_effects 可实例化 ===
	Log.d("--- 钩子1: 持有型数据 ---")
	var hold_cfg := ConfigEffectScript.new()
	hold_cfg.effect_script_path = "res://Core/Effects/draw_effect.gd"
	hold_cfg.params = {"amount": 1}
	var hold_seq := EffectSeqScript.new()
	hold_seq.effects = [hold_cfg]
	var hold_sp := CardSpecialScript.new()
	hold_sp.hold_sequence = hold_seq
	failures += _assert("has_hold=true", hold_sp.has_hold())
	failures += _assert("hold create_effects 返回1", hold_sp.hold_sequence.create_effects().size() == 1)

	# === 钩子3 主动型: active 数据自检 ===
	Log.d("--- 钩子3: 主动型数据 ---")
	var act_sp := CardSpecialScript.new()
	act_sp.active_sequence = seq
	failures += _assert("has_active=true", act_sp.has_active())

	Log.d("[integration_special_card] ====== END ======")
	if failures > 0:
		Log.d("[integration_special_card] FAIL: %d case(s)" % failures)
		get_tree().quit(1)
	else:
		Log.d("[integration_special_card] ALL PASS")
		preload("res://Core/Debug/headless_exit.gd").success()


# 被 BattleAPI.draw_cards 调用（player_controller 桩）
func draw_cards(_n: int) -> void:
	_draw_called += 1


func _make_card(rank: int, suit: int) -> CardData:
	var c := CardDataScript.new()
	c.rank = rank; c.suit = suit; c.id = "%d_%d" % [suit, rank]
	return c


func _assert(label: String, cond: bool) -> int:
	if cond:
		Log.d("  v %s" % label)
		return 0
	Log.d("  x %s" % label)
	return 1