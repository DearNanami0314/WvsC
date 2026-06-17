extends Node

# =========================================================
# 技能结算端到端集成测试 (Demo 0.6)
# 在真实 autoload 环境（Events + BattleAPI 已加载）下运行
# 验证：Skill → create_effects() → EffectStack → BattleAPI → 信号
# 用法：godot --headless --path . res://tests/integration_skill_resolve.tscn
# =========================================================

const SkillResolverScript := preload("res://Core/Resolver/skill_resolver.gd")
const PatternTypesScript := preload("res://Core/Pattern/pattern_types.gd")
const CardDataScript := preload("res://CustomResources/card_data.gd")
const DeckManagerScript := preload("res://Deck/deck_manager.gd")

var _damage_events: Array = []
var _heal_events: Array = []


func _ready() -> void:
	print("[integration_skill_resolve] ====== 开始 ======")
	var failures := 0

	# 监听 BattleAPI 通过 Events 发射的信号
	Events.damage_dealt.connect(_on_damage_dealt)
	Events.heal_applied.connect(_on_heal_applied)

	var resolver = SkillResolverScript.new()

	# --- 测试1：单张技能 → 1点伤害 → damage_dealt 信号 ---
	_damage_events.clear()
	var single := resolver.resolve_played_cards(
		[_make_card(7, CardDataScript.Suit.SPADE)],
		PatternTypesScript.Type.SINGLE,
		{"enemy_target": "player"}
	)
	failures += _assert("单张伤害=1", int(single[0].get("damage", -1)) == 1)
	failures += _assert("单张触发damage_dealt信号", _damage_events.size() == 1)

	# --- 测试2：葫芦技能 → 单伤害效果 12 点 ---
	_damage_events.clear()
	var full_house := resolver.resolve_played_cards(
		[
			_make_card(7, CardDataScript.Suit.SPADE),
			_make_card(7, CardDataScript.Suit.HEART),
			_make_card(7, CardDataScript.Suit.CLUB),
			_make_card(4, CardDataScript.Suit.DIAMOND),
			_make_card(4, CardDataScript.Suit.SPADE),
		],
		PatternTypesScript.Type.FULL_HOUSE,
		{"enemy_target": "player"}
	)
	failures += _assert("葫芦效果数=1", full_house[0].get("effects", []).size() == 1)
	failures += _assert("葫芦伤害=12", int(full_house[0].get("damage", -1)) == 12)

	# --- 测试3：治疗效果走 BattleAPI.heal ---
	_heal_events.clear()
	var deck := DeckManagerScript.new()
	add_child(deck)
	# 弃牌堆放3张牌供治疗回收
	for i in range(3):
		deck.discard_pile.append(_make_card(2, CardDataScript.Suit.HEART))
	BattleAPI.register_deck_manager(deck)
	var healed := BattleAPI.heal(2, {"deck_manager": deck})
	failures += _assert("治疗回收2张", healed == 2)
	failures += _assert("治疗触发heal_applied信号", _heal_events.size() == 1)
	failures += _assert("治疗后就绪堆+2", deck.draw_pile.size() == 2)
	failures += _assert("治疗后弃牌堆-2", deck.discard_pile.size() == 1)

	print("[integration_skill_resolve] ====== 结束 ======")
	if failures > 0:
		print("[integration_skill_resolve] FAIL: %d case(s)" % failures)
		get_tree().quit(1)
	else:
		print("[integration_skill_resolve] ALL PASS")
		get_tree().quit(0)


func _on_damage_dealt(source: String, target: String, amount: int, final_amount: int) -> void:
	_damage_events.append({"source": source, "target": target, "amount": amount, "final": final_amount})


func _on_heal_applied(amount: int, actual: int) -> void:
	_heal_events.append({"amount": amount, "actual": actual})


func _make_card(rank: int, suit: int) -> CardData:
	var card := CardDataScript.new()
	card.rank = rank
	card.suit = suit
	card.id = "%d_%d" % [suit, rank]
	return card


func _assert(label: String, condition: bool) -> int:
	if condition:
		print("  ✓ %s" % label)
		return 0
	print("  ✗ %s" % label)
	return 1
