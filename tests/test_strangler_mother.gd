extends Node

# =========================================================
# 缢母 / 缢茧 / 缢偶 回归测试
# 覆盖：数据、莫比乌斯、关联维持状态、层数缩放、进化、空位召唤、强制出牌
# =========================================================

const ENEMY_REGISTRY := preload("res://Generated/enemy_registry.gd")
const ENEMY_SKILL_REGISTRY := preload("res://Generated/enemy_skill_registry.gd")
const STATUS_REGISTRY := preload("res://Generated/status_registry.gd")
const TRAIT_REGISTRY := preload("res://Generated/enemy_trait_registry.gd")
const STATUS_COMPONENT := preload("res://Core/Status/status_component.gd")
const ENEMY_LIFE := preload("res://Core/Components/enemy_life_component.gd")
const TRAIT_COMPONENT := preload("res://Core/Traits/enemy_trait_component.gd")
const EFFECT_STACK := preload("res://Core/Resolver/effect_stack.gd")
const MAINTAINED_LINK := preload("res://Core/Effects/maintained_link_effect.gd")
const SUMMON_EFFECT := preload("res://Core/Effects/summon_enemy_effect.gd")
const SPADES_A := preload("res://Data/Cards/spades_a.tres")

var _failures := 0


class FakeSummonBattle extends Node:
	var spawn_calls: Array = []
	var free_slot := true

	func get_enemy_controllers() -> Array:
		return []

	func spawn_enemy_by_id(enemy_id: String, _summoner = null):
		spawn_calls.append(enemy_id)
		return null

	func has_free_enemy_slot() -> bool:
		return free_slot


class FakeHandCard extends Node:
	var absorbed: Array = []

	func absorb_damage_async(_source: String, amount: int) -> void:
		absorbed.append(amount)


func _ready() -> void:
	Log.d("[test_strangler_mother] ====== START ======")
	_test_data()
	_test_mobius()
	_test_maintained_link()
	_test_maintained_player_threshold()
	await _test_absorption_scaling()
	await _test_separation_scaling()
	await _test_evolve_and_free_slot()
	await _test_force_play_player_card()

	Log.d("[test_strangler_mother] ====== END ======")
	if _failures > 0:
		Log.d("[test_strangler_mother] FAIL: %d case(s)" % _failures)
		get_tree().quit(1)
		return
	Log.d("[test_strangler_mother] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _test_data() -> void:
	var mother = ENEMY_REGISTRY.get_entry("strangler_mother")
	_assert_true("缢母存在", mother != null)
	if mother != null:
		_assert_eq("缢母 HP", str(mother.max_hp), "56")
		_assert_eq("缢母 威势", str(mother.might), "6")
		_assert_eq("缢母 危险度", str(mother.danger), "5")
		_assert_eq("缢母 技能数", str(mother.skills.size()), "3")
		_assert_eq("缢母 词条数", str(mother.traits.size()), "4")
		_assert_eq("缢母 首个词条", str(mother.traits[0].get("id", "")), "weakness")
		_assert_eq("缢母 炽热弱点数值", str(mother.traits[0].get("amount", 0)), "2")
		_assert_true("缢母 有莫比乌斯", mother.traits.has("mobius"))

	var cocoon = ENEMY_REGISTRY.get_entry("strangler_cocoon")
	_assert_true("缢茧存在", cocoon != null)
	if cocoon != null:
		_assert_eq("缢茧 HP", str(cocoon.max_hp), "8")
		_assert_eq("缢茧 威势", str(cocoon.might), "4")
		_assert_eq("缢茧 技能数", str(cocoon.skills.size()), "1")

	var puppet = ENEMY_REGISTRY.get_entry("strangler_puppet")
	_assert_true("缢偶存在", puppet != null)
	if puppet != null:
		_assert_eq("缢偶 HP", str(puppet.max_hp), "10")
		_assert_eq("缢偶 威势", str(puppet.might), "2")
		_assert_eq("缢偶 词条数", str(puppet.traits.size()), "2")

	var control = ENEMY_SKILL_REGISTRY.get_entry("puppet_control")
	_assert_true("牵绳提线存在", control != null)
	if control != null:
		_assert_eq("牵绳提线牌型", str(control.pattern_type), str(PatternTypes.Type.PAIR))
		_assert_eq("牵绳提线效果数", str(control.effects.size()), "1")
		_assert_true("牵绳提线效果脚本", str(control.effects[0].effect_script_path).ends_with("force_play_random_effect.gd"))

	var weave = ENEMY_SKILL_REGISTRY.get_entry("weave_cocoon")
	_assert_true("缠茧存在", weave != null)
	if weave != null and not weave.effects.is_empty():
		_assert_eq("缠茧召唤目标", str(weave.effects[0].params.get("enemy_id", "")), "strangler_cocoon")
		_assert_true("缠茧需要空位", bool(weave.effects[0].params.get("require_free_slot", false)))

	var drain = ENEMY_SKILL_REGISTRY.get_entry("fate_drain")
	_assert_true("命运汲取存在", drain != null)
	if drain != null and not drain.effects.is_empty():
		_assert_eq("命运汲取目标状态", str(drain.effects[0].params.get("target_status_id", "")), "separation")
		_assert_eq("命运汲取自身状态", str(drain.effects[0].params.get("self_status_id", "")), "absorption")

	var break_skill = ENEMY_SKILL_REGISTRY.get_entry("break_cocoon")
	_assert_true("破茧存在", break_skill != null)
	if break_skill != null and not break_skill.effects.is_empty():
		_assert_eq("破茧进化目标", str(break_skill.effects[0].params.get("enemy_id", "")), "strangler_puppet")

	var wrap = ENEMY_SKILL_REGISTRY.get_entry("wrap_thread")
	_assert_true("缠线存在", wrap != null)
	if wrap != null:
		_assert_eq("缠线效果数", str(wrap.effects.size()), "2")
		if wrap.effects.size() >= 2:
			_assert_eq("缠线伤害", str(wrap.effects[0].params.get("amount", 0)), "2")
			_assert_eq("缠线束缚状态", str(wrap.effects[1].params.get("status_data") != null), "true")

	var separation = STATUS_REGISTRY.get_entry("separation")
	var absorption = STATUS_REGISTRY.get_entry("absorption")
	_assert_true("抽离状态存在", separation != null)
	_assert_true("吸取状态存在", absorption != null)
	if separation != null and absorption != null:
		_assert_true("抽离是维持状态", separation.is_maintained)
		_assert_eq("抽离关联吸取", str(separation.linked_status_id), "absorption")
		_assert_eq("吸取关联抽离", str(absorption.linked_status_id), "separation")
		_assert_true("抽离不随回合衰减", not separation.decays_caster_turn)
		_assert_eq("抽离触发数", str(separation.triggers.size()), "1")
		if separation.triggers.size() == 1:
			_assert_true("抽离不按层数重复触发", not separation.triggers[0].scale_with_stacks)
			_assert_eq("抽离周期效果数", str(separation.triggers[0].effects.size()), "2")

	var mobius = TRAIT_REGISTRY.get_entry("mobius")
	_assert_true("莫比乌斯词条存在", mobius != null and str(mobius.handler) == "mobius")


func _test_mobius() -> void:
	var enemy := Node2D.new()
	enemy.name = "Enemy_0"
	add_child(enemy)
	var life = ENEMY_LIFE.new()
	life.name = "LifeComponent"
	life.max_hp = 56
	enemy.add_child(life)
	var comp = TRAIT_COMPONENT.new()
	comp.name = "EnemyTraitComponent"
	enemy.add_child(comp)
	var data := EnemyData.new()
	data.id = "mobius_test"
	data.enemy_name = "测试莫比乌斯"
	data.max_hp = 56
	data.traits = ["mobius"]
	comp.setup(data, null, null, 0)

	life.take_damage(20, "test")
	_assert_eq("莫比乌斯：36 血不触发", str(life.current_hp), "36")
	life.take_damage(10, "test")
	_assert_eq("莫比乌斯：降到 26 触发回满", str(life.current_hp), "56")
	life.take_damage(20, "test")
	_assert_eq("莫比乌斯：再次掉到 36", str(life.current_hp), "36")
	life.take_damage(30, "test")
	_assert_eq("莫比乌斯：全战斗只触发一次", str(life.current_hp), "6")
	enemy.free()


func _test_maintained_link() -> void:
	var stack = EFFECT_STACK.new()
	var caster := _make_status_holder("Enemy_0", 56, stack, Phase.Side.ENEMY)
	var target := _make_status_holder("PlayerController", 30, stack, Phase.Side.PLAYER)
	var caster_sc = caster.sc
	var target_sc = target.sc

	var effect = MAINTAINED_LINK.new()
	effect.setup({"target_status_id": "separation", "self_status_id": "absorption", "stacks": 1})
	effect.execute({"source_node": caster.node, "targets": [target.node], "caster_side": Phase.Side.ENEMY, "effect_stack": stack})
	_assert_true("关联：目标获得抽离", target_sc.has_status("separation"))
	_assert_true("关联：施法者获得吸取", caster_sc.has_status("absorption"))

	# 再次施加 -> 层数叠加
	effect.execute({"source_node": caster.node, "targets": [target.node], "caster_side": Phase.Side.ENEMY, "effect_stack": stack})
	_assert_eq("关联：抽离可叠层", str(target_sc.get_status_stacks("separation")), "2")
	_assert_eq("关联：吸取可叠层", str(caster_sc.get_status_stacks("absorption")), "2")

	# 移除一方 -> 关联方一并移除
	var sep_status = target_sc.get_status_instance("separation")
	target_sc.remove_status(sep_status)
	_assert_true("关联：移除抽离后吸取消失", not caster_sc.has_status("absorption"))

	# 大伤害打断：阈值 ceil(56/10)=6
	effect.execute({"source_node": caster.node, "targets": [target.node], "caster_side": Phase.Side.ENEMY, "effect_stack": stack})
	Events.damage_dealt.emit("player_skill", "Enemy_0", 5, 5, "slash")
	_assert_true("维持：5 点伤害不打断", target_sc.has_status("separation") and caster_sc.has_status("absorption"))
	Events.damage_dealt.emit("player_skill", "Enemy_0", 6, 6, "slash")
	_assert_true("维持：6 点伤害打断双方", not target_sc.has_status("separation") and not caster_sc.has_status("absorption"))

	# 强力控制打断
	effect.execute({"source_node": caster.node, "targets": [target.node], "caster_side": Phase.Side.ENEMY, "effect_stack": stack})
	caster_sc.apply_status(STATUS_REGISTRY.get_entry("suppress"), 1, caster.node, Phase.Side.PLAYER, 0, "test", false, false, -1, "")
	_assert_true("维持：强力控制打断双方", not target_sc.has_status("separation") and not caster_sc.has_status("absorption"))

	caster.node.free()
	target.node.free()


func _test_maintained_player_threshold() -> void:
	var stack = EFFECT_STACK.new()
	var player_pc := PlayerController.new()
	player_pc.name = "PlayerController"
	add_child(player_pc)
	# 牌库总数 = 抽牌堆 8 + 弃牌堆 8 + 手牌 4 = 20 -> 阈值 ceil(20/10)=2
	for _i in range(8):
		player_pc.deck_manager.draw_pile.append(SPADES_A)
	for _i in range(8):
		player_pc.deck_manager.discard_pile.append(SPADES_A)
	for _i in range(4):
		player_pc.hand_manager.add_card(CardInstance.from_template(SPADES_A))
	var psc = player_pc.get_node_or_null("StatusComponent")
	if psc == null:
		psc = STATUS_COMPONENT.new()
		psc.name = "StatusComponent"
		player_pc.add_child(psc)
	psc.setup(stack, player_pc, player_pc.deck_manager, Phase.Side.PLAYER)
	var enemy_holder := _make_status_holder("Enemy_2", 20, stack, Phase.Side.ENEMY)
	var effect = MAINTAINED_LINK.new()
	effect.setup({"target_status_id": "separation", "self_status_id": "absorption", "stacks": 1})
	effect.execute({"source_node": player_pc, "targets": [enemy_holder.node], "caster_side": Phase.Side.PLAYER, "effect_stack": stack})
	_assert_true("玩家维持：关联施加成功", enemy_holder.sc.has_status("separation") and psc.has_status("absorption"))
	Events.damage_dealt.emit("enemy_0", "PlayerController", 1, 1, "slash")
	_assert_true("玩家维持：低于牌库总数1/10不打断", enemy_holder.sc.has_status("separation") and psc.has_status("absorption"))
	Events.damage_dealt.emit("enemy_0", "PlayerController", 2, 2, "slash")
	_assert_true("玩家维持：达到牌库总数1/10打断", not enemy_holder.sc.has_status("separation") and not psc.has_status("absorption"))
	enemy_holder.node.free()
	player_pc.free()


func _make_status_holder(node_name: String, max_hp: int, stack, side: int) -> Dictionary:
	var node := Node2D.new()
	node.name = node_name
	add_child(node)
	var life = ENEMY_LIFE.new()
	life.name = "LifeComponent"
	life.max_hp = max_hp
	node.add_child(life)
	var sc = STATUS_COMPONENT.new()
	sc.name = "StatusComponent"
	node.add_child(sc)
	sc.setup(stack, null, null, side)
	return {"node": node, "life": life, "sc": sc}


func _test_absorption_scaling() -> void:
	var stack = EFFECT_STACK.new()
	var holder := _make_status_holder("Enemy_1", 56, stack, Phase.Side.ENEMY)
	holder.life.current_hp = 30
	var absorption = STATUS_REGISTRY.get_entry("absorption")
	holder.sc.apply_status(absorption, 2, holder.node, Phase.Side.ENEMY, 0, "test", false, false, -1, "")
	await holder.sc._on_periodic_event("turn_start")
	_assert_eq("吸取按层数回复：2 层回 6", str(holder.life.current_hp), "36")
	_assert_eq("吸取按层数施加活力", str(holder.sc.get_status_stacks("vigor")), "2")
	holder.node.free()


func _test_separation_scaling() -> void:
	var stack = EFFECT_STACK.new()
	var holder := _make_status_holder("PlayerController", 30, stack, Phase.Side.PLAYER)
	var hand := FakeHandCard.new()
	hand.name = "HandCardComponent"
	holder.node.add_child(hand)
	BattleAPI.register_player_controller(holder.node)
	var separation = STATUS_REGISTRY.get_entry("separation")
	holder.sc.apply_status(separation, 2, holder.node, Phase.Side.ENEMY, 0, "test", false, false, -1, "")
	await holder.sc._on_periodic_event("turn_start")
	_assert_eq("抽离按层数造成 2 层共 6 点伤害", str(hand.absorbed), str([6]))
	_assert_eq("抽离按层数施加虚损", str(holder.sc.get_status_stacks("fraying")), "2")
	BattleAPI.register_player_controller(null)
	holder.node.free()


func _test_evolve_and_free_slot() -> void:
	# 召唤空位检查
	var fake := FakeSummonBattle.new()
	add_child(fake)
	var summon = SUMMON_EFFECT.new()
	summon.setup({"enemy_id": "strangler_cocoon", "require_free_slot": true})
	fake.free_slot = false
	summon.execute({"battle_controller": fake, "enemy_controller": null})
	_assert_eq("满位时不召唤", str(fake.spawn_calls.size()), "0")
	fake.free_slot = true
	summon.execute({"battle_controller": fake, "enemy_controller": null})
	_assert_eq("有空位时召唤缢茧", str(fake.spawn_calls), str(["strangler_cocoon"]))
	fake.free()

	# 真实战斗：缢茧原地进化为缢偶
	var cfg := BattleConfig.new()
	cfg.battle_id = "cocoon_test"
	cfg.display_name = "缢茧进化测试"
	cfg.can_flee = false
	cfg.enemies.append(ENEMY_REGISTRY.get_entry("strangler_cocoon"))
	var scene = load("res://Battle/battle.tscn")
	var inst = scene.instantiate()
	inst.battle_config = cfg
	add_child(inst)
	await get_tree().process_frame
	await get_tree().process_frame
	var ctrls: Array = inst.get_enemy_controllers()
	_assert_eq("进化：初始 1 敌人", str(ctrls.size()), "1")
	if ctrls.size() == 1:
		var ctrl = ctrls[0]
		var old_pos: Vector2 = ctrl.get_parent().position
		_assert_true("进化：初始有空位", inst.has_free_enemy_slot())
		var ok: bool = inst.evolve_enemy(ctrl, "strangler_puppet")
		_assert_true("进化：执行成功", ok)
		_assert_eq("进化：数据变为缢偶", str(ctrl.get_enemy_data().id), "strangler_puppet")
		_assert_eq("进化：HP 回满", str(ctrl.get_parent().get_node("LifeComponent").current_hp), "10")
		_assert_eq("进化：威势变为 2", str(ctrl.get_might()), "2")
		_assert_true("进化：保留原站位", ctrl.get_parent().position == old_pos)
		var trait_comp = ctrl.get_parent().get_node_or_null("EnemyTraitComponent")
		_assert_true("进化：刷出缢偶词条", trait_comp != null and trait_comp.has_trait("weakness"))
	inst.queue_free()
	await get_tree().process_frame


func _test_force_play_player_card() -> void:
	var pc := PlayerController.new()
	add_child(pc)
	pc.current_phase = Phase.PlayerPhase.TURN_END
	var card = CardInstance.from_template(SPADES_A)
	pc.hand_manager.add_card(card)
	var played: bool = await pc.force_play_random_hand_card()
	_assert_true("强制出牌：非出牌阶段也可打出", played)
	_assert_eq("强制出牌：手牌被消耗", str(pc.hand_manager.get_card_count()), "0")
	pc.free()


func _assert_true(label: String, cond: bool) -> void:
	if cond:
		Log.d("  PASS %s" % label)
	else:
		_failures += 1
		Log.d("  FAIL %s" % label)


func _assert_eq(label: String, actual: String, expected: String) -> void:
	if actual == expected:
		Log.d("  PASS %s" % label)
	else:
		_failures += 1
		Log.d("  FAIL %s: actual=%s expected=%s" % [label, actual, expected])
