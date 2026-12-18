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
const MERLIN := preload("res://Data/merlin.tres")

var _damage_events: Array = []
var _heal_events: Array = []


func _ready() -> void:
	Log.d("[integration_skill_resolve] ====== 开始 ======")
	var failures := 0

	# 监听 BattleAPI 通过 Events 发射的信号
	Events.damage_dealt.connect(_on_damage_dealt)
	Events.heal_applied.connect(_on_heal_applied)

	var resolver = SkillResolverScript.new()
	# 当前技能表来自角色槽位，必须先注入梅林的槽位→技能映射
	resolver.configure(MERLIN.get_skill_slot_map())

	# 创建 stub enemy Node 作为技能目标 (v2 修复: 之前传字符串 "player" 导致 DamageEffect 跳过)
	var stub_enemy := Node.new()
	stub_enemy.name = "StubEnemy"
	add_child(stub_enemy)

	# --- 测试1：单张技能 → 1点伤害 → damage_dealt 信号 ---
	_damage_events.clear()
	var single := await resolver.resolve_played_cards(
		[_make_card(7, CardDataScript.Suit.SPADE)],
		PatternTypesScript.Type.SINGLE,
		{"enemy_target": stub_enemy}
	)
	failures += _assert("单张伤害=1", int(single[0].get("damage", -1)) == 1)
	failures += _assert("单张触发damage_dealt信号", _damage_events.size() == 1)

	# --- 测试2：葫芦技能 → 单伤害效果 12 点 ---
	_damage_events.clear()
	var full_house := await resolver.resolve_played_cards(
		[
			_make_card(7, CardDataScript.Suit.SPADE),
			_make_card(7, CardDataScript.Suit.HEART),
			_make_card(7, CardDataScript.Suit.CLUB),
			_make_card(4, CardDataScript.Suit.DIAMOND),
			_make_card(4, CardDataScript.Suit.SPADE),
		],
		PatternTypesScript.Type.FULL_HOUSE,
		{"enemy_target": stub_enemy}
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

	Log.d("[integration_skill_resolve] ====== 结束 ======")
	if failures > 0:
		Log.d("[integration_skill_resolve] FAIL: %d case(s)" % failures)
		get_tree().quit(1)
	else:
		Log.d("[integration_skill_resolve] ALL PASS")
		preload("res://Core/Debug/headless_exit.gd").success()


func _on_damage_dealt(source: String, target: String, amount: int, final_amount: int, _damage_type: String = "physical") -> void:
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
		Log.d("  ✓ %s" % label)
		return 0
	Log.d("  ✗ %s" % label)
	return 1
