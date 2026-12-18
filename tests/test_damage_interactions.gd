extends Node

# =========================================================
# Demo 1.7.4 伤害类型 / 弱点 / 抗力 / 免疫 回归测试
# 覆盖：通用三状态 + 运行时伤害类型、通用叠加规则、乘区顺序、免疫、持续时间、DoT
# =========================================================

const DamageEffectScript := preload("res://Core/Effects/damage_effect.gd")
const DotDamageEffectScript := preload("res://Core/Effects/dot_damage_effect.gd")
const EffectStackScript := preload("res://Core/Resolver/effect_stack.gd")
const StatusComponentScript := preload("res://Core/Status/status_component.gd")
const DeckManagerScript := preload("res://Deck/deck_manager.gd")

const WEAKNESS := preload("res://Data/Statuses/weakness.tres")
const RESISTANCE := preload("res://Data/Statuses/resistance.tres")
const IMMUNITY := preload("res://Data/Statuses/immunity.tres")
const VULNERABLE := preload("res://Data/Statuses/vulnerable.tres")
const AVALON := preload("res://Data/Statuses/avalon_protection.tres")
const STRENGTH := preload("res://Data/Statuses/strength.tres")

var _failures := 0


class TestLife:
	extends LifeComponent

	var last_damage := 0

	func _init() -> void:
		max_hp = 9999
		current_hp = 9999

	func take_damage(amount: int, _source: String) -> void:
		last_damage = amount
		current_hp = maxi(current_hp - amount, 0)

	func is_dead() -> bool:
		return current_hp <= 0


func _ready() -> void:
	Log.d("[test_damage_interactions] ====== START ======")
	_test_type_definitions()
	_test_generic_status_values()
	await _test_damage_order()
	await _test_immunity()
	await _test_dot()
	_test_duration()

	Log.d("[test_damage_interactions] ====== END ======")
	if _failures > 0:
		Log.d("[test_damage_interactions] FAIL: %d case(s)" % _failures)
		get_tree().quit(1)
		return
	Log.d("[test_damage_interactions] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _test_type_definitions() -> void:
	_assert_eq("伤害类型共 10 种", str(DamageTypes.ALL.size()), "10")
	_assert_eq("空值归一化为挥砍", DamageTypes.normalize(""), "slash")
	_assert_eq("旧 physical 归一化为挥砍", DamageTypes.normalize("physical"), "slash")
	_assert_true("穿刺属于物理", DamageTypes.is_physical("pierce"))
	_assert_true("灼烧不属于物理", not DamageTypes.is_physical("burn"))
	_assert_eq("灼烧显示名", DamageTypes.display_name("burn"), "灼烧")
	_assert_eq("弱点是通用状态", WEAKNESS.id, "weakness")
	_assert_eq("弱点叠加规则", str(WEAKNESS.stack_aggregation), str(StatusData.StackAggregation.MAX))
	_assert_eq("免疫叠加规则", str(IMMUNITY.stack_aggregation), str(StatusData.StackAggregation.UNIQUE))


func _test_generic_status_values() -> void:
	var ctx := _make_target()
	var sc: StatusComponent = ctx.sc

	# 同一伤害类型的多个弱点：取最高，不叠加
	_apply(sc, WEAKNESS, 5, "burn", "a")
	_apply(sc, WEAKNESS, 3, "burn", "b")
	_assert_eq("多个灼烧弱点不叠加取最高", str(sc.get_status_value("weakness", "burn")), "5")
	_assert_eq("多个弱点实例独立存在", str(sc.get_statuses().size()), "2")

	# 同一个通用弱点状态可以绑定不同伤害类型
	_apply(sc, WEAKNESS, 7, "slash", "a")
	_assert_eq("挥砍弱点独立", str(sc.get_status_value("weakness", "slash")), "7")
	_assert_eq("灼烧弱点不受影响", str(sc.get_status_value("weakness", "burn")), "5")
	_assert_eq("不同伤害类型可共存", str(sc.get_statuses().size()), "3")

	# 抗力同样按 MAX 聚合
	_apply(sc, RESISTANCE, 4, "burn", "a")
	_apply(sc, RESISTANCE, 2, "burn", "b")
	_assert_eq("多个灼烧抗力取最高", str(sc.get_status_value("resistance", "burn")), "4")
	_assert_eq("弱点/抗力净值", str(sc.modify_incoming_damage(10, "burn")), "11")
	_assert_eq("挥砍只吃挥砍弱点", str(sc.modify_incoming_damage(10, "slash")), "17")

	# 移除弱点后，抗力单独生效并把伤害压到 0
	for st in sc.get_statuses():
		if st.data.id == "weakness":
			sc.remove_status(st)
	_assert_eq("抗力最低减到 0", str(sc.modify_incoming_damage(2, "burn")), "0")
	_assert_eq("无对应弱点时普通伤害", str(sc.modify_incoming_damage(10, "slash")), "10")
	ctx.node.queue_free()


func _test_damage_order() -> void:
	# 10 + 力量2 + 弱点5 - 抗力4 = 13；易伤 ×1.5 = 19.5 → 20
	var ctx := _make_target()
	_apply(ctx.sc, WEAKNESS, 5, "burn", "weak")
	_apply(ctx.sc, RESISTANCE, 4, "burn", "res")
	_apply(ctx.sc, VULNERABLE, 1, "", "vuln")
	var source := _make_source_with_strength(2)
	await _deal(ctx.node, 10, "burn", source)
	_assert_eq("加算先于易伤", str(ctx.life.last_damage), "20")

	# 固定减伤也属于加算区：10 - 阿瓦隆2 = 8；易伤 ×1.5 = 12
	var ctx2 := _make_target()
	_apply(ctx2.sc, AVALON, 2, "", "avalon")
	_apply(ctx2.sc, VULNERABLE, 1, "", "vuln")
	await _deal(ctx2.node, 10, "slash")
	_assert_eq("固定减伤先于易伤", str(ctx2.life.last_damage), "12")
	ctx.node.queue_free()
	ctx2.node.queue_free()
	source.queue_free()


func _test_immunity() -> void:
	var ctx := _make_target()
	_apply(ctx.sc, IMMUNITY, 1, "burn", "immune")
	_apply(ctx.sc, WEAKNESS, 5, "burn", "weak")
	_assert_eq("免疫无视伤害", str(ctx.sc.modify_incoming_damage(99, "burn")), "0")
	await _deal(ctx.node, 99, "burn")
	_assert_eq("免疫时实际伤害为 0", str(ctx.life.last_damage), "0")
	ctx.node.queue_free()


func _test_dot() -> void:
	# DoT 不吃力量/易伤，但弱点/抗力/免疫生效：1×2 + 5 = 7
	var ctx := _make_target()
	_apply(ctx.sc, WEAKNESS, 5, "burn", "weak")
	_apply(ctx.sc, VULNERABLE, 1, "", "vuln")
	var effect = DotDamageEffectScript.new()
	effect.setup({"amount": 1, "damage_type": "burn"})
	var stack := EffectStackScript.new()
	stack.push(effect, {
		"targets": [ctx.node],
		"source": "dot_test",
		"status_stacks": 2,
	})
	await stack.resolve_all()
	_assert_eq("DoT 弱点生效且不吃易伤", str(ctx.life.last_damage), "7")
	ctx.node.queue_free()


func _test_duration() -> void:
	var ctx := _make_target()
	var sc: StatusComponent = ctx.sc
	_apply(sc, WEAKNESS, 5, "burn", "dur", 2)
	_assert_eq("持续时间初始化", str(sc.get_statuses()[0].remaining_turns), "2")
	sc._on_turn_started(Phase.Side.ENEMY)
	_assert_eq("非携带者回合不计时", str(sc.get_statuses()[0].remaining_turns), "2")
	sc._on_turn_started(Phase.Side.PLAYER)
	_assert_eq("携带者回合 -1", str(sc.get_statuses()[0].remaining_turns), "1")
	sc._on_turn_started(Phase.Side.PLAYER)
	_assert_eq("持续时间归零移除", str(sc.get_statuses().size()), "0")

	# -1 = 常驻，不随回合消失
	_apply(sc, RESISTANCE, 2, "burn", "hold:test", -1)
	sc._on_turn_started(Phase.Side.PLAYER)
	sc._on_turn_started(Phase.Side.PLAYER)
	_assert_eq("常驻状态不消失", str(sc.get_statuses().size()), "1")
	_assert_eq("常驻状态层数保留", str(sc.get_statuses()[0].current_stacks), "2")
	ctx.node.queue_free()

	# 免疫重复施加：同一来源只刷新持续时间，不增加条目
	var ctx2 := _make_target()
	_apply(ctx2.sc, IMMUNITY, 1, "burn", "imm", 2)
	_apply(ctx2.sc, IMMUNITY, 1, "burn", "imm", 5)
	_assert_eq("免疫刷新不叠加", str(ctx2.sc.get_statuses().size()), "1")
	_assert_eq("免疫持续时间刷新", str(ctx2.sc.get_statuses()[0].remaining_turns), "5")
	ctx2.node.queue_free()


func _apply(sc: StatusComponent, data: StatusData, stacks: int, damage_type_id: String,
		source_id: String = "", duration: int = -1) -> void:
	sc.apply_status(
		data, stacks, null, Phase.Side.PLAYER, 0, source_id,
		false, false, duration, damage_type_id,
	)


func _make_target() -> Dictionary:
	var node := Node.new()
	node.name = "Target"
	add_child(node)
	var sc := StatusComponentScript.new()
	sc.name = "StatusComponent"
	node.add_child(sc)
	var deck := DeckManagerScript.new()
	add_child(deck)
	sc.setup(EffectStackScript.new(), null, deck, Phase.Side.PLAYER)
	var life := TestLife.new()
	life.name = "LifeComponent"
	node.add_child(life)
	return {"node": node, "sc": sc, "life": life, "deck": deck}


func _make_source_with_strength(stacks: int) -> Node:
	var node := Node.new()
	node.name = "Source"
	add_child(node)
	var sc := StatusComponentScript.new()
	sc.name = "StatusComponent"
	node.add_child(sc)
	var deck := DeckManagerScript.new()
	add_child(deck)
	sc.setup(EffectStackScript.new(), null, deck, Phase.Side.PLAYER)
	_apply(sc, STRENGTH, stacks, "", "src")
	return node


func _deal(target: Node, amount: int, damage_type: String, source_node: Node = null) -> void:
	var effect = DamageEffectScript.new()
	effect.setup({"amount": amount, "damage_type": damage_type})
	var stack := EffectStackScript.new()
	stack.push(effect, {
		"targets": [target],
		"source": "test",
		"source_node": source_node,
	})
	await stack.resolve_all()


func _assert_true(label: String, cond: bool) -> void:
	if cond:
		Log.d("  v %s" % label)
		return
	_failures += 1
	Log.d("  x %s" % label)


func _assert_eq(label: String, actual: String, expected: String) -> void:
	_assert_true("%s (%s == %s)" % [label, actual, expected], actual == expected)
