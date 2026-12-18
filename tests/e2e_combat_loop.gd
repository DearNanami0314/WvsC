extends Node

# =========================================================
# F2 程序化端到端测试 v2：绕过 class_name 限制，直接验证核心链路
# 验证：Effect → EffectStack LIFO → BattleAPI → 信号 → 组件
# 用法：godot --headless --path . res://tests/e2e_combat_loop.tscn
# =========================================================

const DamageEffectPath := "res://Core/Effects/damage_effect.gd"
const DrawEffectPath := "res://Core/Effects/draw_effect.gd"
const HealEffectPath := "res://Core/Effects/heal_effect.gd"
const BlockEffectPath := "res://Core/Effects/block_effect.gd"
const StripBlockPath := "res://Core/Effects/strip_block_effect.gd"
const EffectStackScript := preload("res://Core/Resolver/effect_stack.gd")
const DeckManagerScript := preload("res://Deck/deck_manager.gd")
const BlockScript := preload("res://Core/Components/block_component.gd")
const CardDataScript := preload("res://CustomResources/card_data.gd")

var _damage_events: Array = []
var _heal_events: Array = []
var _block_events: Array = []


func _ready() -> void:
	Log.d("[e2e_combat_loop] ====== START ======")
	var failures := 0

	Events.damage_dealt.connect(_on_damage_dealt)
	Events.heal_applied.connect(_on_heal_applied)
	Events.block_added.connect(_on_block_added)

	# === 测试1: DamageEffect → BattleAPI → damage_dealt ===
	Log.d("--- 测试1: DamageEffect → Block吸收 → damage_dealt ---")
	_damage_events.clear()

	var Dmg = load(DamageEffectPath)
	var dmg_effect = Dmg.new()
	dmg_effect.setup({"amount": 5, "damage_type": "physical"})

	var target := Node.new()
	target.name = "TestTarget"
	add_child(target)

	var block := BlockScript.new()
	block.name = "BlockComponent"
	target.add_child(block)
	block.add_block(2)

	var deck := DeckManagerScript.new()
	add_child(deck)
	BattleAPI.register_deck_manager(deck)

	var stack := EffectStackScript.new()
	stack.push(dmg_effect, {"targets": [target], "source": "e2e_test", "source_node": self})
	await stack.resolve_all()

	failures += _assert("damage_dealt 信号触发", _damage_events.size() == 1)
	failures += _assert("原始伤害=5", int(_damage_events[0].amount) == 5)
	failures += _assert("穿透=3 (5-2护甲)", int(_damage_events[0].final) == 3)
	failures += _assert("护甲清零", block.current_block == 0)

	# === 测试2: 多次伤害串行 (LIFO) ===
	Log.d("--- 测试2: EffectStack 多次伤害 LIFO ---")
	_damage_events.clear()

	var fx1 = Dmg.new(); fx1.setup({"amount": 2})
	var fx2 = Dmg.new(); fx2.setup({"amount": 3})
	var fx3 = Dmg.new(); fx3.setup({"amount": 4})

	var stack2 := EffectStackScript.new()
	stack2.push(fx3, {"targets": [target], "source": "e2e_test", "source_node": self})
	stack2.push(fx2, {"targets": [target], "source": "e2e_test", "source_node": self})
	stack2.push(fx1, {"targets": [target], "source": "e2e_test", "source_node": self})
	await stack2.resolve_all()

	failures += _assert("3次伤害信号", _damage_events.size() == 3)
	failures += _assert("第一次=2", int(_damage_events[0].amount) == 2)

	# === 测试3: Heal → heal_applied ===
	Log.d("--- 测试3: HealEffect → heal_applied ---")
	_heal_events.clear()

	for i in range(3):
		var c := CardDataScript.new()
		c.id = "ht%d" % i; c.rank = 1
		deck.discard_pile.append(c)

	var Heal = load(HealEffectPath)
	var heal_eff = Heal.new()
	heal_eff.setup({"amount": 2})

	var stack3 := EffectStackScript.new()
	stack3.push(heal_eff, {"deck_manager": deck, "player_controller": self})
	await stack3.resolve_all()

	failures += _assert("治疗回收2张", deck.draw_pile.size() == 2)
	failures += _assert("弃牌堆剩1张", deck.discard_pile.size() == 1)
	failures += _assert("heal_applied信号", _heal_events.size() == 1)

	# === 测试4: Block + StripBlock 链 ===
	Log.d("--- 测试4: Block → StripBlock 链 ---")
	_block_events.clear()

	var target2 := Node.new()
	target2.name = "TestTarget2"
	add_child(target2)
	var block2 := BlockScript.new()
	block2.name = "BlockComponent"
	target2.add_child(block2)

	var Block = load(BlockEffectPath)
	var Strip = load(StripBlockPath)

	var block_eff = Block.new(); block_eff.setup({"amount": 4})
	var strip_eff = Strip.new(); strip_eff.setup({"amount": 2})

	var stack4 := EffectStackScript.new()
	stack4.push(strip_eff, {"targets": [target2], "source": "e2e_test"})
	stack4.push(block_eff, {"targets": [target2], "source": "e2e_test"})
	await stack4.resolve_all()

	failures += _assert("护甲=4-2=2", block2.current_block == 2)
	failures += _assert("block_added信号", _block_events.size() > 0)

	# === 测试5: 边界安全 ===
	Log.d("--- 测试5: EffectStack 安全边界 ---")
	var stack5 := EffectStackScript.new()
	await stack5.resolve_all()
	failures += _assert("空栈无异常", true)

	stack5.push(null, {})
	failures += _assert("push null 忽略", stack5.is_empty())

	# === 结果 ===
	Log.d("[e2e_combat_loop] ====== END ======")
	if failures > 0:
		Log.d("[e2e_combat_loop] FAIL: %d case(s)" % failures)
		get_tree().quit(1)
	else:
		Log.d("[e2e_combat_loop] ALL PASS")
		preload("res://Core/Debug/headless_exit.gd").success()


func _on_damage_dealt(source: String, target: String, amount: int, final_amount: int, _damage_type: String = "physical") -> void:
	_damage_events.append({"source": source, "target": target, "amount": amount, "final": final_amount})


func _on_heal_applied(amount: int, actual: int) -> void:
	_heal_events.append({"amount": amount, "actual": actual})


func _on_block_added(target: String, amount: int) -> void:
	_block_events.append({"target": target, "amount": amount})


func _assert(label: String, condition: bool) -> int:
	if condition:
		Log.d("  ✓ %s" % label)
		return 0
	Log.d("  ✗ %s" % label)
	return 1