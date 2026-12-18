extends Node

# =========================================================
# 纺锤体回归测试
# 覆盖：数据、连结/伴生、纺线墙（伴生生命总和护盾）、
#       命运线的挑拨（对子化 + 威势+2，排除自身）、
#       提线（随机其他命线收束眷属额外行动）、战斗配置特化
# =========================================================

const ENEMY_REGISTRY := preload("res://Generated/enemy_registry.gd")
const ENEMY_SKILL_REGISTRY := preload("res://Generated/enemy_skill_registry.gd")
const TRAIT_REGISTRY := preload("res://Generated/enemy_trait_registry.gd")
const TRAIT_COMPONENT := preload("res://Core/Traits/enemy_trait_component.gd")
const ENEMY_LIFE := preload("res://Core/Components/enemy_life_component.gd")
const BLOCK_COMPONENT := preload("res://Core/Components/block_component.gd")
const EFFECT_STACK := preload("res://Core/Resolver/effect_stack.gd")
const FATE_EFFECT := preload("res://Core/Effects/fate_provocation_effect.gd")
const EXTRA_ACTION_EFFECT := preload("res://Core/Effects/extra_enemy_action_effect.gd")
const BALANCE_INFO := preload("res://Core/Query/battle_info_query.gd")

var _failures := 0


class FakePlayer extends Node:
	var deck_manager = null
	var effect_stack = null

	func get_effect_stack():
		return effect_stack


class FakeEnemyCtrl extends Node:
	var data: EnemyData
	var _enemy_index := 0
	var life: EnemyLifeComponent
	var block: BlockComponent
	var planned_hand: Array = []
	var might_bonus := 0
	var replanned := false
	var extra_actions := 0
	var battle = null

	func get_enemy_data() -> EnemyData:
		return data

	func get_enemy_index() -> int:
		return _enemy_index

	func get_battle_controller():
		return battle

	func get_planned_hand() -> Array:
		return planned_hand

	func replan() -> void:
		replanned = true

	func add_might_bonus(amount: int) -> void:
		might_bonus += amount

	func get_might() -> int:
		return int(data.might) + might_bonus

	func has_method_extra() -> bool:
		return true


class FakeBattle extends Node:
	var ctrls: Array = []
	var queued: Array = []

	func get_enemy_controllers() -> Array:
		return ctrls

	func queue_extra_enemy_action(ctrl) -> void:
		queued.append(ctrl)


func _ready() -> void:
	Log.d("[test_spindle_body] ====== START ======")
	_test_data()
	_test_overrides()
	await _test_thread_wall()
	await _test_fate_provocation()
	_test_puppet_strings()
	await _test_link_and_symbiosis()
	await _test_battle_override_and_link_integration()
	await _test_summon_positions()
	Log.d("[test_spindle_body] ====== END ======")
	if _failures > 0:
		Log.d("[test_spindle_body] FAIL: %d case(s)" % _failures)
		get_tree().quit(1)
		return
	Log.d("[test_spindle_body] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _test_data() -> void:
	var e = ENEMY_REGISTRY.get_entry("spindle_body")
	_assert_true("纺锤体存在", e != null)
	if e == null:
		return
	_assert_eq("HP", str(e.max_hp), "36")
	_assert_eq("威势", str(e.might), "6")
	_assert_eq("危险度", str(e.danger), "4")
	_assert_eq("技能数", str(e.skills.size()), "4")
	_assert_eq("词条数", str(e.traits.size()), "5")
	_assert_eq("立绘", str(e.art_path), "res://Art/Enemies/fangchuiti.png")
	for sid in ["thread_wall", "fate_provocation", "puppet_strings", "bind_knot"]:
		_assert_true("技能存在: %s" % sid, ENEMY_SKILL_REGISTRY.get_entry(sid) != null)
	_assert_eq("纺线墙牌型", str(ENEMY_SKILL_REGISTRY.get_entry("thread_wall").pattern_type), str(PatternTypes.Type.THREE_OF_A_KIND))
	_assert_eq("命运线的挑拨牌型", str(ENEMY_SKILL_REGISTRY.get_entry("fate_provocation").pattern_type), str(PatternTypes.Type.PAIR))
	_assert_eq("提线牌型", str(ENEMY_SKILL_REGISTRY.get_entry("puppet_strings").pattern_type), str(PatternTypes.Type.SINGLE))
	_assert_true("连结词条存在", TRAIT_REGISTRY.get_entry("link") != null)
	_assert_true("伴生词条存在", TRAIT_REGISTRY.get_entry("symbiosis") != null)


func _test_overrides() -> void:
	var ed := EnemyData.new()
	ed.id = "override_target"
	ed.enemy_name = "原怪"
	ed.max_hp = 10
	ed.might = 2
	ed.traits = ["fate_convergence"]
	var leader := EnemyData.new()
	leader.id = "override_leader"
	leader.max_hp = 20
	leader.traits = ["link"]

	var cfg := BattleConfig.new()
	cfg.enemies.append(leader)
	cfg.enemies.append(ed)
	cfg.enemy_overrides = [{
		"index": 1,
		"add_traits": [{"id": "symbiosis", "leader": 0}],
		"max_hp": 8,
	}]
	var d0 := cfg.get_enemy_data_for_index(0)
	var d1 := cfg.get_enemy_data_for_index(1)
	_assert_eq("特化: 未配置索引保留原数据", str(d0.max_hp), "20")
	_assert_eq("特化: max_hp 覆盖", str(d1.max_hp), "8")
	_assert_eq("特化: 追加词条数量", str(d1.traits.size()), "2")
	_assert_eq("特化: 追加伴生领导者", str(int((d1.traits[1] as Dictionary).get("leader", -1))), "0")
	_assert_eq("特化: 原敌人数据未被修改", str(ed.max_hp), "10")


func _make_enemy(battle: Node, idx: int, enemy_id: String, traits: Array, skills: Array = []) -> FakeEnemyCtrl:
	var holder := Node2D.new()
	holder.name = "Enemy_%d" % idx
	battle.add_child(holder)
	var ctrl := FakeEnemyCtrl.new()
	ctrl.name = "EnemyController"
	ctrl._enemy_index = idx
	ctrl.battle = battle
	ctrl.data = EnemyData.new()
	ctrl.data.id = enemy_id
	ctrl.data.enemy_name = enemy_id
	ctrl.data.might = 3
	ctrl.data.traits = traits
	ctrl.data.skills = skills
	holder.add_child(ctrl)
	ctrl.life = ENEMY_LIFE.new()
	ctrl.life.name = "LifeComponent"
	ctrl.life.max_hp = 20
	holder.add_child(ctrl.life)
	ctrl.life.current_hp = 20
	ctrl.block = BLOCK_COMPONENT.new()
	ctrl.block.name = "BlockComponent"
	holder.add_child(ctrl.block)
	var player := FakePlayer.new()
	player.name = "Player"
	player.effect_stack = EFFECT_STACK.new()
	add_child(player)
	holder.set_meta("player", player)
	var comp = TRAIT_COMPONENT.new()
	comp.name = "EnemyTraitComponent"
	holder.add_child(comp)
	comp.setup(ctrl.data, ctrl, player, idx)
	return ctrl


func _run_skill(battle: FakeBattle, skill_id: String, caster: FakeEnemyCtrl, extra_ctx: Dictionary = {}) -> void:
	var skill = ENEMY_SKILL_REGISTRY.get_entry(skill_id)
	if skill == null:
		_assert_true("技能存在: %s" % skill_id, false)
		return
	var stack := EFFECT_STACK.new()
	var ctx := {
		"battle_controller": battle,
		"effect_stack": stack,
		"source_node": caster.get_parent(),
		"enemy_controller": caster,
		"targets": [caster.get_parent()],
		"caster_side": Phase.Side.ENEMY,
	}
	for k in extra_ctx.keys():
		ctx[k] = extra_ctx[k]
	var effects: Array = skill.create_effects()
	for i in range(effects.size() - 1, -1, -1):
		stack.push(effects[i], ctx)
	await stack.resolve_all()


func _test_thread_wall() -> void:
	var battle := FakeBattle.new()
	add_child(battle)
	var leader := _make_enemy(battle, 0, "spindle_body", ["link", "fate_convergence"])
	var s1 := _make_enemy(battle, 1, "silk_knot_mite", [{"id": "symbiosis", "leader": 0}])
	var s2 := _make_enemy(battle, 2, "silk_knot_mite", [{"id": "symbiosis", "leader": 0}])
	var non_sym := _make_enemy(battle, 3, "silk_knot_mite", ["fate_convergence"]) # 非伴生不计数
	battle.ctrls = [leader, s1, s2, non_sym]
	s1.life.current_hp = 6
	s2.life.current_hp = 4
	await _run_skill(battle, "thread_wall", leader)
	_assert_eq("纺线墙护盾 = 伴生生命总和", str(leader.block.current_block), "10")
	battle.free()


func _test_fate_provocation() -> void:
	var battle := FakeBattle.new()
	add_child(battle)
	var leader := _make_enemy(battle, 0, "spindle_body", ["fate_convergence", "link"])
	var kin := _make_enemy(battle, 1, "silk_knot_mite", ["fate_convergence"])
	var other := _make_enemy(battle, 2, "villager", [])
	battle.ctrls = [leader, kin, other]
	# 眷属手牌：两张黑桃不同点数 + 一张红桃
	var c1 = CardInstance.from_template(preload("res://Data/Cards/spades_a.tres"))
	var c2 = CardInstance.from_template(preload("res://Data/Cards/spades_a.tres"))
	var c3 = CardInstance.from_template(preload("res://Data/Cards/spades_a.tres"))
	c1.suit = CardData.Suit.SPADE
	c1.rank = 2
	c2.suit = CardData.Suit.SPADE
	c2.rank = 8
	c3.suit = CardData.Suit.HEART
	c3.rank = 5
	kin.planned_hand = [c1, c2, c3]
	leader.planned_hand = [CardInstance.from_template(preload("res://Data/Cards/spades_a.tres"))]
	await _run_skill(battle, "fate_provocation", leader)
	_assert_eq("挑拨: 同花色牌化为对子", str(c1.rank), str(c2.rank))
	_assert_eq("挑拨: 异花色牌不变", str(c3.rank), "5")
	_assert_eq("挑拨: 眷属威势 +2", str(kin.might_bonus), "2")
	_assert_eq("挑拨: 纺锤体不加威势", str(leader.might_bonus), "0")
	_assert_true("挑拨: 触发重算计划", kin.replanned)
	_assert_true("挑拨: 非眷属不受影响", not other.replanned)
	battle.free()


func _test_puppet_strings() -> void:
	var battle := FakeBattle.new()
	add_child(battle)
	var leader := _make_enemy(battle, 0, "spindle_body", ["fate_convergence"])
	var kin1 := _make_enemy(battle, 1, "silk_knot_mite", ["fate_convergence"])
	var kin2 := _make_enemy(battle, 2, "spindle_body", ["fate_convergence"])
	var nonkin := _make_enemy(battle, 3, "villager", [])
	battle.ctrls = [leader, kin1, kin2, nonkin]
	await _run_skill(battle, "puppet_strings", leader)
	_assert_eq("提线: 随机一个其他眷属额外行动", str(battle.queued.size()), "1")
	_assert_true("提线: 不选施法者自身", not battle.queued.has(leader))
	_assert_true("提线: 不选非命线收束敌人", not battle.queued.has(nonkin))
	battle.free()


func _test_link_and_symbiosis() -> void:
	# 直接用节点模拟连结召唤 + 伴生死亡规则（真实 BattleController 行为在集成中验证）
	var battle := FakeBattle.new()
	add_child(battle)
	var leader := _make_enemy(battle, 0, "spindle_body", ["link"])
	leader.life.max_hp = 10
	leader.life.current_hp = 10
	var sym := _make_enemy(battle, 1, "silk_knot_mite", [{"id": "symbiosis", "leader": 0}])
	sym.life.max_hp = 6
	sym.life.current_hp = 6
	battle.ctrls = [leader, sym]
	_assert_eq("伴生查询: 施法者伴生生命总和", str(BattleQuery.symbiont_hp({
		"enemy_controller": leader,
		"source_node": leader.get_parent(),
		"battle_controller": battle,
	})), "6")
	sym.life.take_damage(100, "test")
	_assert_true("伴生: 领导者存活时不会死亡", not sym.life.is_dead())
	_assert_eq("伴生: 致命伤害后 HP 为 0", str(sym.life.current_hp), "0")
	# 领导者死亡 → 伴生立即死亡
	leader.life.take_damage(100, "test")
	await get_tree().process_frame
	_assert_true("伴生: 领导者死亡后立即死亡", sym.life.is_dead())
	battle.free()


func _test_battle_override_and_link_integration() -> void:
	var leader := EnemyData.new()
	leader.id = "spindle_test_leader"
	leader.enemy_name = "连结测试首领"
	leader.max_hp = 10
	leader.might = 1
	leader.traits = ["link"]
	var kin := EnemyData.new()
	kin.id = "spindle_test_kin"
	kin.enemy_name = "特化测试眷属"
	kin.max_hp = 12
	kin.might = 1
	kin.traits = ["fate_convergence"]
	var cfg := BattleConfig.new()
	cfg.battle_id = "spindle_test_battle"
	cfg.display_name = "纺锤体集成测试"
	cfg.can_flee = false
	cfg.enemies.append(leader)
	cfg.enemies.append(kin)
	cfg.enemy_overrides = [{
		"index": 1,
		"add_traits": [{"id": "symbiosis", "leader": 0}],
		"max_hp": 8,
	}]
	var scene = load("res://Battle/battle.tscn")
	if scene == null:
		_assert_true("集成: battle.tscn 可加载", false)
		return
	var inst = scene.instantiate()
	inst.battle_config = cfg
	add_child(inst)
	await get_tree().process_frame
	await get_tree().process_frame
	var ctrls: Array = inst.get_enemy_controllers()
	_assert_eq("集成: 生成 2 个敌人", str(ctrls.size()), "2")
	if ctrls.size() >= 2:
		var kin_node = ctrls[1].get_parent()
		var kin_life = kin_node.get_node_or_null("LifeComponent")
		_assert_eq("集成: 特化 max_hp 生效", str(kin_life.max_hp) if kin_life != null else "?", "8")
		var kin_traits = kin_node.get_node_or_null("EnemyTraitComponent")
		_assert_true("集成: 特化追加伴生", kin_traits != null and kin_traits.has_trait("symbiosis"))
		if kin_traits != null:
			_assert_eq("集成: 伴生领导者索引", str(int(kin_traits.get_trait_params("symbiosis").get("leader", -1))), "0")
		# 连结：动态召唤物自动获得伴生并以首领为领导者
		var spawned = inst.spawn_enemy_by_id("silk_knot_mite", ctrls[0])
		_assert_true("集成: 连结召唤成功", spawned != null)
		if spawned != null:
			var spawned_traits = spawned.get_parent().get_node_or_null("EnemyTraitComponent")
			_assert_true("集成: 召唤物获得伴生", spawned_traits != null and spawned_traits.has_trait("symbiosis"))
			if spawned_traits != null:
				_assert_eq("集成: 召唤物伴生领导者", str(int(spawned_traits.get_trait_params("symbiosis").get("leader", -1))), "0")
	inst.queue_free()
	await get_tree().process_frame


func _test_summon_positions() -> void:
	var cfg := BattleConfig.new()
	cfg.battle_id = "summon_pos_test"
	cfg.display_name = "召唤站位测试"
	cfg.can_flee = false
	cfg.enemies.append(ENEMY_REGISTRY.get_entry("skin_stitcher"))
	var scene = load("res://Battle/battle.tscn")
	if scene == null:
		_assert_true("站位: battle.tscn 可加载", false)
		return
	var inst = scene.instantiate()
	inst.battle_config = cfg
	add_child(inst)
	await get_tree().process_frame
	await get_tree().process_frame
	var ctrls: Array = inst.get_enemy_controllers()
	_assert_eq("站位: 单敌战斗初始 1 敌人", str(ctrls.size()), "1")
	if ctrls.size() == 1:
		var summoner = ctrls[0]
		var summoned = inst.spawn_enemy_by_id("silk_knot_mite", summoner)
		_assert_true("站位: 召唤成功", summoned != null)
		if summoned != null:
			var p0: Vector2 = summoner.get_parent().position
			var p1: Vector2 = summoned.get_parent().position
			_assert_true("站位: 召唤物不叠在召唤者身上", p0 != p1)
			_assert_true("站位: 召唤物填充空闲位置", p1 == cfg.get_auto_positions()[1])
	inst.queue_free()
	await get_tree().process_frame


func _assert_true(label: String, cond: bool) -> void:
	if cond:
		Log.d("  PASS " + label)
	else:
		_failures += 1
		Log.d("  FAIL " + label)


func _assert_eq(label: String, actual: String, expected: String) -> void:
	if actual == expected:
		Log.d("  PASS " + label)
	else:
		_failures += 1
		Log.d("  FAIL %s: got=%s want=%s" % [label, actual, expected])
