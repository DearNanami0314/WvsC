extends Node

# =========================================================
# 怪物词条系统回归测试 (Demo 1.8-P1)
# 覆盖：数据/注册表、突袭判定、强韧、不死→亡魂、腐蚀、腐化、低语、
#       弱点/抗力/免疫（含 physical 组）
# =========================================================

const TRAIT_COMPONENT := preload("res://Core/Traits/enemy_trait_component.gd")
const ENEMY_LIFE := preload("res://Core/Components/enemy_life_component.gd")
const STATUS_COMPONENT := preload("res://Core/Status/status_component.gd")
const BLOCK_COMPONENT := preload("res://Core/Components/block_component.gd")
const DECK_MANAGER := preload("res://Deck/deck_manager.gd")
const EFFECT_STACK := preload("res://Core/Resolver/effect_stack.gd")

const TRAIT_REGISTRY := preload("res://Generated/enemy_trait_registry.gd")
const STATUS_REGISTRY := preload("res://Generated/status_registry.gd")
const ENEMY_REGISTRY := preload("res://Generated/enemy_registry.gd")
const ENEMY_SKILL_REGISTRY := preload("res://Generated/enemy_skill_registry.gd")
const SPADES_A := preload("res://Data/Cards/spades_a.tres")
const VULNERABLE := preload("res://Data/Statuses/vulnerable.tres")

var _failures := 0
var _died_count := 0


## 最小玩家替身：词条组件只需要 deck_manager + get_effect_stack()
class StubPlayer:
	extends Node

	var deck_manager = null
	var effect_stack = null

	func get_effect_stack():
		return effect_stack


func _ready() -> void:
	Log.d("[test_enemy_traits] ====== START ======")
	Events.enemy_died.connect(_on_enemy_died)

	_test_registry()
	_test_silk_gland()
	_test_thick_skin_and_blind_sac()
	_test_nimble_and_zhenbeishou()
	_test_linked()
	_test_live_enemy_traits()
	_test_ambush()
	_test_tough()
	_test_tough_delay()
	_test_corrode()
	_test_corrupt()
	_test_whisper()
	_test_damage_interaction()
	await _test_undying()
	await _test_ambush_integration()
	await _test_linked_deck_integration()

	Log.d("[test_enemy_traits] ====== END ======")
	if _failures > 0:
		Log.d("[test_enemy_traits] FAIL: %d case(s)" % _failures)
		get_tree().quit(1)
		return
	Log.d("[test_enemy_traits] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


# =========================================================
# 数据
# =========================================================

func _test_registry() -> void:
	_assert_true("词条定义已扩充（>=18）", TRAIT_REGISTRY.all_entries().size() >= 18)
	for id in ["ambush", "tough", "undying", "corrode", "corrupt", "whisper", "weakness", "resistance", "immunity", "chaos_factor", "fate_convergence", "thick_skin", "nimble", "tear", "link", "symbiosis", "mobius"]:
		var d = TRAIT_REGISTRY.get_entry(id)
		_assert_true("词条存在: %s" % id, d != null and not str(d.handler).is_empty())
	var linked = TRAIT_REGISTRY.get_entry("fate_convergence")
	if linked != null:
		_assert_eq("命线收束名称", str(linked.trait_name), "命线收束")
		_assert_eq("命线收束 handler", str(linked.handler), "deck_even")
		_assert_eq("命线收束牌堆模式", str(linked.deck_mode), "even")
		_assert_eq("命线收束品质", str(linked.rarity), "0")
		_assert_eq("命线收束品质名", EnemyTraitData.rarity_name(linked.rarity), "普通")
	var corrupt = TRAIT_REGISTRY.get_entry("corrupt")
	if corrupt != null:
		_assert_eq("腐化品质", EnemyTraitData.rarity_name(corrupt.rarity), "负面")
	var ambush = TRAIT_REGISTRY.get_entry("ambush")
	if ambush != null:
		_assert_eq("突袭品质", EnemyTraitData.rarity_name(ambush.rarity), "普通")
		_assert_eq("普通品质颜色", EnemyTraitData.rarity_color(ambush.rarity).to_html(false), "6fa8ff")
	var undying = TRAIT_REGISTRY.get_entry("undying")
	if undying != null:
		_assert_eq("不死品质名", EnemyTraitData.rarity_name(undying.rarity), "普通")
	_assert_true("亡魂状态存在", STATUS_REGISTRY.get_entry("undying_spirit") != null)


func _test_silk_gland() -> void:
	var d = TRAIT_REGISTRY.get_entry("silk_gland")
	_assert_true("丝腺词条存在", d != null)
	if d != null:
		_assert_eq("丝腺名称", str(d.trait_name), "丝腺")
		_assert_eq("丝腺 handler", str(d.handler), "silk_gland")
		_assert_eq("丝腺品质", EnemyTraitData.rarity_name(d.rarity), "普通")
	var ctx := _make_enemy(["silk_gland"])
	_assert_eq("丝腺束缚加成", str(ctx.comp.get_bound_bonus()), "1")
	var target := Node.new()
	add_child(target)
	var target_sc = STATUS_COMPONENT.new()
	target_sc.name = "StatusComponent"
	target.add_child(target_sc)
	var eff = preload("res://Core/Effects/apply_status_effect.gd").new()
	eff.params = {"status_data": STATUS_REGISTRY.get_entry("bound"), "stacks": 2}
	eff.execute({"targets": [target], "caster_side": Phase.Side.ENEMY, "source_node": ctx.enemy})
	_assert_eq("丝腺施加束缚 +1", str(target_sc.get_status_stacks("bound")), "3")
	target.free()
	_cleanup(ctx)

	var e = ENEMY_REGISTRY.get_entry("spindle_larva")
	_assert_true("纺锤幼体数据存在", e != null)
	if e != null:
		_assert_eq("纺锤幼体 HP", str(e.max_hp), "14")
		_assert_eq("纺锤幼体威势", str(e.might), "3")
		_assert_eq("纺锤幼体危险度", str(e.danger), "2")
		_assert_eq("纺锤幼体技能数", str(e.skills.size()), "3")
		_assert_eq("纺锤幼体词条数", str(e.traits.size()), "4")
		_assert_true("纺锤幼体立绘", str(e.art_path).ends_with("fangchuitiyouti.png"))

	var silk = ENEMY_SKILL_REGISTRY.get_entry("spider_silk_attack")
	_assert_true("吐丝攻击存在", silk != null)
	if silk != null:
		_assert_eq("吐丝攻击描述", str(silk.description), "吐丝缠绕攻击对方。")
	var knot = ENEMY_SKILL_REGISTRY.get_entry("bind_knot")
	_assert_true("结绳存在", knot != null)
	if knot != null:
		_assert_eq("结绳描述", str(knot.description), "用丝线紧紧地束缚对方。")
	var cocoon = ENEMY_SKILL_REGISTRY.get_entry("cocoon")
	_assert_true("缩茧存在", cocoon != null)
	if cocoon != null:
		_assert_eq("缩茧描述", str(cocoon.description), "缩入茧中，保护自己。")
		var block_value := -1
		for ef in cocoon.effects:
			if ef != null and str(ef.effect_script_path).ends_with("block_effect.gd"):
				block_value = int(ef.params.get("amount", -1))
		_assert_eq("缩茧护盾 2", str(block_value), "2")


func _test_thick_skin_and_blind_sac() -> void:
	var d = TRAIT_REGISTRY.get_entry("thick_skin")
	_assert_true("thick skin data", d != null)
	if d != null:
		_assert_eq("thick skin handler", str(d.handler), "thick_skin")
		_assert_eq("thick skin rarity", EnemyTraitData.rarity_name(d.rarity), "普通")

	var ctx1 := _make_enemy([{"id": "thick_skin", "amount": 1}])
	_assert_eq("thick skin amount 1", str(ctx1.comp.modify_incoming_damage(5, "slash")), "4")
	_cleanup(ctx1)

	var ctx2 := _make_enemy([{"id": "thick_skin", "amount": 2}])
	_assert_eq("thick skin amount 2", str(ctx2.comp.modify_incoming_damage(5, "slash")), "3")
	_cleanup(ctx2)

	var ctx3 := _make_enemy([{"id": "thick_skin", "amount": 1}])
	var dealt := BattleAPI.deal_damage("player", ctx3.enemy, 5, "slash")
	_assert_eq("thick skin battleapi reduced", str(dealt), "4")
	_assert_eq("thick skin battleapi hp", str(ctx3.life.current_hp), "6")
	_cleanup(ctx3)

	var e = ENEMY_REGISTRY.get_entry("blind_sac")
	_assert_true("blind sac data", e != null)
	if e != null:
		_assert_eq("blind sac hp", str(e.max_hp), "20")
		_assert_eq("blind sac might", str(e.might), "4")
		_assert_eq("blind sac danger", str(e.danger), "2")
		_assert_eq("blind sac skills", str(e.skills.size()), "2")
		_assert_eq("blind sac traits", str(e.traits.size()), "4")
		_assert_true("blind sac art", str(e.art_path).ends_with("mangnang.png"))

	var throat = ENEMY_REGISTRY.get_entry("throat_ripper")
	if throat != null:
		var has_fate := false
		for t in throat.traits:
			if t is String and str(t) == "fate_convergence":
				has_fate = true
			elif t is Dictionary and str(t.get("id", "")) == "fate_convergence":
				has_fate = true
		_assert_true("throat fate convergence", has_fate)


func _test_nimble_and_zhenbeishou() -> void:
	var d = TRAIT_REGISTRY.get_entry("nimble")
	_assert_true("灵巧词条存在", d != null)
	if d != null:
		_assert_eq("灵巧 handler", str(d.handler), "nimble")

	var ctx := _make_enemy([{"id": "nimble", "amount": 2}])
	var sc = ctx.enemy.get_node("StatusComponent")
	_assert_eq("灵巧开场闪避 2", str(sc.get_status_stacks("divine_shield")), "2")
	_assert_eq("灵巧标签", str(ctx.comp.get_labels()[0]), "灵巧 2")
	_cleanup(ctx)

	var e = ENEMY_REGISTRY.get_entry("zhenbeishou")
	_assert_true("针背兽数据存在", e != null)
	if e != null:
		_assert_eq("针背兽 HP", str(e.max_hp), "17")
		_assert_eq("针背兽威势", str(e.might), "4")
		_assert_eq("针背兽危险度", str(e.danger), "2")
		_assert_eq("针背兽技能数", str(e.skills.size()), "1")
		_assert_eq("针背兽词条数", str(e.traits.size()), "4")
		_assert_true("针背兽立绘", str(e.art_path).ends_with("zhenbeishou.png"))


func _test_linked() -> void:
	var data := EnemyData.new()
	data.id = "linked_test"
	data.max_hp = 10
	data.traits = ["fate_convergence"]
	_assert_eq("连结解析牌堆模式", EnemyTraitComponent.get_deck_mode_for(data), "even")

	var ctx := _make_enemy(["fate_convergence"])
	_assert_eq("连结词条实例化", str(ctx.comp.assignments.size()), "1")
	_assert_eq("连结标签名", str(ctx.comp.get_labels()[0]), "命线收束")
	_cleanup(ctx)


## 当前正式数据：村民/深潜者无词条；祭司/Boss 挂混沌因子
func _test_live_enemy_traits() -> void:
	for id in ["villager", "deep_one"]:
		var d = ENEMY_REGISTRY.get_entry(id)
		_assert_true("%s 数据存在" % id, d != null)
		if d != null:
			_assert_eq("%s 暂未配置词条" % id, str(d.traits.size()), "0")

	for id in ["fanatic_priest", "boss_tentacle"]:
		var d = ENEMY_REGISTRY.get_entry(id)
		_assert_true("%s 数据存在" % id, d != null)
		if d != null:
			_assert_eq("%s 词条数量" % id, str(d.traits.size()), "1")
			if d.traits.size() > 0:
				_assert_eq("%s 词条 id" % id, str(d.traits[0].get("id", "")), "chaos_factor")

	var mite = ENEMY_REGISTRY.get_entry("silk_knot_mite")
	_assert_true("线结螨数据存在", mite != null)
	if mite != null:
		_assert_eq("线结螨名称", str(mite.enemy_name), "线结螨")
		_assert_eq("线结螨 HP", str(mite.max_hp), "6")
		_assert_eq("线结螨威势", str(mite.might), "1")
		_assert_eq("线结螨危险度", str(mite.danger), "1")
		_assert_eq("线结螨词条数量", str(mite.traits.size()), "3")
		_assert_true("线结螨立绘路径", str(mite.art_path).ends_with("xianjieman.png"))

	var throat = ENEMY_REGISTRY.get_entry("throat_ripper")
	_assert_true("裂喉数据存在", throat != null)
	if throat != null:
		_assert_eq("裂喉 HP", str(throat.max_hp), "10")
		_assert_eq("裂喉威势", str(throat.might), "2")
		_assert_eq("裂喉危险度", str(throat.danger), "1")
		_assert_eq("裂喉技能数", str(throat.skills.size()), "1")
		_assert_eq("裂喉词条数", str(throat.traits.size()), "4")
		_assert_true("裂喉立绘路径", str(throat.art_path).ends_with("liehou.png"))
		_assert_true("裂喉立绘资源存在", ResourceLoader.exists(str(throat.art_path)))
		_assert_eq("裂喉词条1 id", str(throat.traits[0].get("id", "")), "weakness")
		_assert_eq("裂喉词条1 类型", str(throat.traits[0].get("damage_type", "")), "burn")
		_assert_eq("裂喉词条2 类型", str(throat.traits[1].get("damage_type", "")), "freeze")
		_assert_eq("裂喉词条3", str(throat.traits[2]), "ambush")


# =========================================================
# 逐条词条
# =========================================================

func _test_ambush() -> void:
	var ctx := _make_enemy(["ambush"])
	_assert_true("突袭 wants_ambush", ctx.comp.wants_ambush())
	_cleanup(ctx)


func _test_tough() -> void:
	var ctx := _make_enemy([{"id": "tough", "amount": 1}])
	ctx.sc.apply_status(VULNERABLE, 3, ctx.enemy, Phase.Side.PLAYER, 0, "test")
	_assert_eq("强韧前易伤", str(ctx.sc.get_status_stacks("vulnerable")), "3")
	ctx.comp._on_turn_ended(Phase.Side.ENEMY)
	_assert_eq("强韧后易伤", str(ctx.sc.get_status_stacks("vulnerable")), "2")
	_cleanup(ctx)

	# 词条来源的弱点不应被强韧衰减
	var ctx2 := _make_enemy([
		{"id": "tough", "amount": 1},
		{"id": "weakness", "damage_type": "burn", "amount": 5},
	])
	ctx2.comp._on_turn_ended(Phase.Side.ENEMY)
	_assert_true("词条弱点不生成状态", not ctx2.sc.has_status("weakness"))
	_assert_eq("强韧不影响词条弱点", str(int(ctx2.comp.get_damage_interaction("burn").get("weakness", 0))), "5")
	_cleanup(ctx2)


func _test_tough_delay() -> void:
	var ctx := _make_enemy([{"id": "tough", "amount": 1}])
	ctx.sc.apply_status(VULNERABLE, 2, ctx.enemy, Phase.Side.PLAYER, 1, "delay")
	ctx.comp._on_turn_ended(Phase.Side.ENEMY)
	_assert_eq("强韧遵守 delay（第1次不衰减）", str(ctx.sc.get_status_stacks("vulnerable")), "2")
	ctx.comp._on_turn_ended(Phase.Side.ENEMY)
	_assert_eq("强韧 delay 消耗后衰减", str(ctx.sc.get_status_stacks("vulnerable")), "1")
	_cleanup(ctx)


func _test_corrode() -> void:
	var ctx := _make_enemy([{"id": "corrode", "amount": 2}])
	var player := Node.new()
	player.name = "CorrodeTarget"
	add_child(player)
	var bc = BLOCK_COMPONENT.new()
	bc.name = "BlockComponent"
	player.add_child(bc)
	bc.add_block(5)

	ctx.comp._on_damage_incoming("enemy_0", player, 10, "slash")
	_assert_eq("腐蚀削甲 2 点", str(bc.current_block), "3")
	player.free()
	_cleanup(ctx)


func _test_corrupt() -> void:
	var ctx := _make_enemy([{"id": "corrupt", "max_per_turn": 1}], true)
	var dm = ctx.deck
	for _i in range(3):
		dm.discard_pile.append(CardInstance.from_template(SPADES_A))

	# 受到两次伤害，但每回合最多污染 1 张
	ctx.comp._on_damage_dealt("player_skill", "Enemy_0", 5, 5, "slash")
	ctx.comp._on_damage_dealt("player_skill", "Enemy_0", 5, 5, "slash")
	ctx.comp._on_turn_ended(Phase.Side.PLAYER)

	var corrupted := 0
	for c in dm.discard_pile:
		if c is CardInstance and c.corrupted:
			corrupted += 1
	_assert_eq("腐化最多 1 张/回合", str(corrupted), "1")
	_cleanup(ctx)


func _test_whisper() -> void:
	var ctx := _make_enemy([{"id": "whisper", "amount": 1}], true)
	var dm = ctx.deck
	for _i in range(5):
		dm.draw_pile.append(CardInstance.from_template(SPADES_A))

	ctx.comp._on_turn_started(Phase.Side.PLAYER)
	_assert_eq("低语后抽牌堆", str(dm.draw_pile.size()), "4")
	_assert_eq("低语后弃牌堆", str(dm.discard_pile.size()), "1")
	_cleanup(ctx)


func _test_damage_interaction() -> void:
	# 弱点 5 灼烧：被动词条，不挂状态
	var ctx1 := _make_enemy([{"id": "weakness", "damage_type": "burn", "amount": 5}])
	_assert_true("弱点不生成状态", not ctx1.sc.has_status("weakness") and ctx1.sc.get_statuses().is_empty())
	_assert_eq("弱点 5 灼烧", str(ctx1.comp.get_damage_interaction("burn").get("weakness", 0)), "5")
	_assert_eq("弱点结算 +5", str(ctx1.comp.modify_damage_interaction(10, "burn")), "15")
	_assert_eq("弱点不影响其他类型", str(ctx1.comp.modify_damage_interaction(10, "slash")), "10")
	_cleanup(ctx1)

	# 抗力 3 毒素
	var ctx2 := _make_enemy([{"id": "resistance", "damage_type": "poison", "amount": 3}])
	_assert_true("抗力不生成状态", ctx2.sc.get_statuses().is_empty())
	_assert_eq("抗力 3 毒素", str(ctx2.comp.get_damage_interaction("poison").get("resistance", 0)), "3")
	_assert_eq("抗力最低 0", str(ctx2.comp.modify_damage_interaction(2, "poison")), "0")
	_assert_eq("抗力减伤 3", str(ctx2.comp.modify_damage_interaction(10, "poison")), "7")
	_cleanup(ctx2)

	# 免疫 物理（伤害组）
	var ctx3 := _make_enemy([{"id": "immunity", "damage_type": "physical"}])
	_assert_true("免疫不生成状态", ctx3.sc.get_statuses().is_empty())
	_assert_true("物理免疫 slash", bool(ctx3.comp.get_damage_interaction("slash").get("immunity", false)))
	_assert_true("物理免疫 pierce", bool(ctx3.comp.get_damage_interaction("pierce").get("immunity", false)))
	_assert_true("物理免疫 blunt", bool(ctx3.comp.get_damage_interaction("blunt").get("immunity", false)))
	_assert_true("物理免疫不影响灼烧", not bool(ctx3.comp.get_damage_interaction("burn").get("immunity", false)))
	_assert_eq("物理免疫结算为 0", str(ctx3.comp.modify_damage_interaction(10, "slash")), "0")
	_assert_eq("灼烧伤害正常", str(ctx3.comp.modify_damage_interaction(10, "burn")), "10")
	_cleanup(ctx3)


func _test_undying() -> void:
	_died_count = 0
	var ctx := _make_enemy(["undying"])
	var life = ctx.life
	var sc = ctx.sc
	var stack = ctx.stack

	life.take_damage(5, "test")
	_assert_eq("不死前 HP", str(life.current_hp), "5")

	life.take_damage(10, "test")
	_assert_eq("致命后 HP=0", str(life.current_hp), "0")
	_assert_true("获得亡魂状态", sc.has_status("undying_spirit"))
	_assert_true("亡魂期间未死亡", not life.is_dead())
	_assert_eq("亡魂期间未广播死亡", str(_died_count), "0")

	# 亡魂消散 → on_remove_effects: force_death
	for st in sc.get_statuses():
		if st.data.id == "undying_spirit":
			sc.remove_status(st)
			break
	await stack.resolve_all()

	_assert_true("亡魂消散后死亡", life.is_dead())
	_assert_eq("死亡广播一次", str(_died_count), "1")
	_cleanup(ctx)


func _test_ambush_integration() -> void:
	# 临时战斗：1 个突袭敌人，威势 1，单张技能给自己 2 护甲
	var skill := EnemySkill.new()
	skill.id = "test_ambush_block"
	skill.skill_name = "测试护甲"
	skill.pattern_type = PatternTypes.Type.SINGLE
	skill.target_type = Skill.TargetType.SELF
	var ce := ConfiguredEffect.new()
	ce.effect_script_path = "res://Core/Effects/block_effect.gd"
	ce.params = {"amount": 2}
	skill.effects.append(ce)

	var ed := EnemyData.new()
	ed.id = "ambush_test_enemy"
	ed.enemy_name = "突袭测试怪"
	ed.max_hp = 10
	ed.might = 1
	ed.traits = ["ambush"]
	ed.skills = [skill]

	var cfg := BattleConfig.new()
	cfg.battle_id = "ambush_test"
	cfg.battle_type = BattleConfig.BattleType.NORMAL
	cfg.display_name = "突袭测试"
	cfg.can_flee = false
	cfg.enemies.append(ed)

	var scene = load("res://Battle/battle.tscn")
	if scene == null:
		_assert_true("突袭集成: battle.tscn 可加载", false)
		return
	var inst = scene.instantiate()
	inst.battle_config = cfg
	add_child(inst)

	# 突袭：抽牌 + 行动在玩家第 1 回合前完成（含动画/行动延迟）
	await get_tree().create_timer(2.0).timeout

	var ctrls: Array = inst.get_enemy_controllers()
	_assert_true("突袭集成: 生成敌人", ctrls.size() == 1)
	if ctrls.size() == 1:
		var enemy_node = ctrls[0].get_parent()
		var bc = enemy_node.get_node_or_null("BlockComponent")
		_assert_true("突袭集成: 敌人有护甲组件", bc != null)
		if bc != null:
			_assert_eq("突袭: 玩家回合前已行动（获得 2 护甲）", str(bc.current_block), "2")

	inst.queue_free()
	await get_tree().process_frame


func _test_linked_deck_integration() -> void:
	var ed := EnemyData.new()
	ed.id = "linked_deck_test"
	ed.enemy_name = "连结测试怪"
	ed.max_hp = 10
	ed.might = 1
	ed.traits = ["fate_convergence"]

	var cfg := BattleConfig.new()
	cfg.battle_id = "linked_deck_test"
	cfg.battle_type = BattleConfig.BattleType.NORMAL
	cfg.display_name = "连结牌堆测试"
	cfg.can_flee = false
	cfg.enemies.append(ed)

	var scene = load("res://Battle/battle.tscn")
	if scene == null:
		_assert_true("连结集成: battle.tscn 可加载", false)
		return
	var inst = scene.instantiate()
	inst.battle_config = cfg
	add_child(inst)
	await get_tree().process_frame
	await get_tree().process_frame

	var ctrls: Array = inst.get_enemy_controllers()
	_assert_true("连结集成: 生成敌人", ctrls.size() == 1)
	if ctrls.size() == 1:
		var deck = ctrls[0]._monster_deck
		_assert_true("连结集成: 注入独立牌堆", deck != null)
		if deck != null:
			_assert_eq("连结集成: 牌堆模式", str(deck.mode), "even")
			var total_cards: int = deck.get_draw_count() + deck.get_discard_count() + ctrls[0].get_planned_hand_size()
			_assert_true("连结集成: 总牌数 23~24（行动中可能已抽 1 张）", total_cards >= 23 and total_cards <= 24)

	inst.queue_free()
	await get_tree().process_frame


# =========================================================
# 装配
# =========================================================

func _make_enemy(traits: Array, with_deck: bool = false) -> Dictionary:
	var enemy := Node2D.new()
	enemy.name = "Enemy_0"
	add_child(enemy)

	var life = ENEMY_LIFE.new()
	life.name = "LifeComponent"
	life.max_hp = 10
	enemy.add_child(life)

	var sc = STATUS_COMPONENT.new()
	sc.name = "StatusComponent"
	enemy.add_child(sc)

	var dm = null
	if with_deck:
		dm = DECK_MANAGER.new()
		add_child(dm)

	var player := StubPlayer.new()
	player.name = "Player"
	player.deck_manager = dm
	add_child(player)

	var stack = EFFECT_STACK.new()
	player.effect_stack = stack
	sc.setup(stack, player, dm, Phase.Side.ENEMY)

	var data := EnemyData.new()
	data.id = "test_enemy"
	data.enemy_name = "测试怪"
	data.max_hp = 10
	data.traits = traits

	var comp = TRAIT_COMPONENT.new()
	comp.name = "EnemyTraitComponent"
	enemy.add_child(comp)
	comp.setup(data, null, player, 0)
	comp.on_battle_start()

	return {
		"enemy": enemy,
		"life": life,
		"sc": sc,
		"comp": comp,
		"stack": stack,
		"deck": dm,
		"player": player,
	}


func _cleanup(ctx: Dictionary) -> void:
	if ctx.get("enemy") != null:
		ctx.enemy.free()
	if ctx.get("player") != null:
		ctx.player.free()
	if ctx.get("deck") != null:
		ctx.deck.free()


func _on_enemy_died(_index: int) -> void:
	_died_count += 1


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
