extends Node

# =========================================================
# 缝皮人回归测试
# 覆盖：数据、撕裂词条、缝合卡牌状态与打出校验、
#       役使（召唤/治疗/护盾）、牵绳（额外行动排队）
# =========================================================

const ENEMY_REGISTRY := preload("res://Generated/enemy_registry.gd")
const ENEMY_SKILL_REGISTRY := preload("res://Generated/enemy_skill_registry.gd")
const TRAIT_REGISTRY := preload("res://Generated/enemy_trait_registry.gd")
const CARD_STATUS_REGISTRY := preload("res://Generated/card_status_registry.gd")
const TEAR_HANDLER := preload("res://Core/Traits/handlers/tear_trait.gd")
const ENEMY_LIFE := preload("res://Core/Components/enemy_life_component.gd")
const BLOCK_COMPONENT := preload("res://Core/Components/block_component.gd")
const EXTRA_ACTION_EFFECT := preload("res://Core/Effects/extra_enemy_action_effect.gd")
const EFFECT_STACK := preload("res://Core/Resolver/effect_stack.gd")
const CARD_STATUS_SERVICE := preload("res://Core/Cards/card_status_service.gd")
const SPADES_A := preload("res://Data/Cards/spades_a.tres")

var _failures := 0


class FakeCtrl extends Node:
	var data: EnemyData
	var life: EnemyLifeComponent
	var block: BlockComponent
	var _enemy_index := 0

	func get_enemy_data() -> EnemyData:
		return data


class FakeBattle extends Node:
	var ctrls: Array = []
	var spawn_calls: Array = []
	var queued: Array = []

	func get_enemy_controllers() -> Array:
		return ctrls

	func spawn_enemy_by_id(enemy_id: String, _summoner = null):
		spawn_calls.append(enemy_id)
		return null

	func queue_extra_enemy_action(ctrl) -> void:
		queued.append(ctrl)


func _ready() -> void:
	Log.d("[test_skin_stitcher] ====== START ======")
	_test_enemy_data()
	_test_tear()
	await _test_drive_mite()
	_test_extra_action()
	await _test_stitched_validation()
	Log.d("[test_skin_stitcher] ====== END ======")
	if _failures > 0:
		Log.d("[test_skin_stitcher] FAIL: %d case(s)" % _failures)
		get_tree().quit(1)
		return
	Log.d("[test_skin_stitcher] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _test_enemy_data() -> void:
	var e = ENEMY_REGISTRY.get_entry("skin_stitcher")
	_assert_true("缝皮人存在", e != null)
	if e == null:
		return
	_assert_eq("HP", str(e.max_hp), "30")
	_assert_eq("威势", str(e.might), "4")
	_assert_eq("危险度", str(e.danger), "3")
	_assert_eq("技能数", str(e.skills.size()), "3")
	_assert_eq("词条数", str(e.traits.size()), "4")
	_assert_eq("立绘", str(e.art_path), "res://Art/Enemies/fengpiren.png")
	_assert_true("立绘资源存在", ResourceLoader.exists(str(e.art_path)))
	var viv = ENEMY_SKILL_REGISTRY.get_entry("vivisect")
	var pull = ENEMY_SKILL_REGISTRY.get_entry("thread_pull")
	var drive = ENEMY_SKILL_REGISTRY.get_entry("drive_mite")
	_assert_eq("开膛手花色", str(viv.allowed_suits), str(["SPADE", "CLUB"]))
	_assert_eq("牵绳花色", str(pull.allowed_suits), str(["HEART", "DIAMOND"]))
	_assert_eq("役使牌型", str(drive.pattern_type), str(PatternTypes.Type.PAIR))
	_assert_eq("缝合状态存在", str(CARD_STATUS_REGISTRY.get_entry("stitched") != null), "true")
	_assert_eq("撕裂词条存在", str(TRAIT_REGISTRY.get_entry("tear") != null), "true")


func _test_tear() -> void:
	var h = TEAR_HANDLER.new()
	h.setup(null, TRAIT_REGISTRY.get_entry("tear"), {"amount": 2})
	_assert_eq("撕裂增伤", str(h.modify_outgoing_damage(1, "slash")), "3")
	_assert_eq("撕裂标签", h.get_label(), "撕裂 2")


func _test_drive_mite() -> void:
	var battle := FakeBattle.new()
	add_child(battle)

	# 场上无线结螨 → 召唤
	await _run_drive_mite(battle)
	_assert_eq("无线结螨时召唤", str(battle.spawn_calls), str(["silk_knot_mite"]))

	# 已有两只：一只受伤 → 治疗 3；一只满血 → +2 护盾
	var damaged := _make_mite(battle, 0, 6, 2)
	var full := _make_mite(battle, 1, 6, 6)
	battle.ctrls = [damaged, full]
	await _run_drive_mite(battle)
	_assert_eq("受伤线结螨回复 3", str(damaged.life.current_hp), "5")
	_assert_eq("满血线结螨 +2 护盾", str(full.block.current_block), "2")
	_assert_eq("受伤线结螨无护盾", str(damaged.block.current_block), "0")

	battle.free()


func _run_drive_mite(battle: Node) -> void:
	var skill = ENEMY_SKILL_REGISTRY.get_entry("drive_mite")
	if skill == null:
		_assert_true("役使技能存在", false)
		return
	var stack := EFFECT_STACK.new()
	var ctx := {
		"battle_controller": battle,
		"effect_stack": stack,
		"source_node": battle,
		"targets": [],
	}
	var effects: Array = skill.create_effects()
	for i in range(effects.size() - 1, -1, -1):
		stack.push(effects[i], ctx)
	await stack.resolve_all()


func _test_extra_action() -> void:
	var battle := FakeBattle.new()
	add_child(battle)
	var mite := _make_mite(battle, 0, 6, 6)
	battle.ctrls = [mite]
	var eff = EXTRA_ACTION_EFFECT.new()
	eff.setup({"enemy_id": "silk_knot_mite"})
	eff.execute({"battle_controller": battle})
	_assert_eq("牵绳排队线结螨额外行动", str(battle.queued.size()), "1")
	battle.free()


func _test_stitched_validation() -> void:
	var pc := PlayerController.new()
	add_child(pc)
	pc.current_phase = Phase.PlayerPhase.PLAY
	var c1 = CardInstance.from_template(SPADES_A)
	var c2 = CardInstance.from_template(SPADES_A)
	c1.rank = 1
	c2.rank = 3
	var data = CARD_STATUS_REGISTRY.get_entry("stitched")
	CARD_STATUS_SERVICE.apply(c1, data)
	CARD_STATUS_SERVICE.apply(c2, data)
	pc.hand_manager.add_card(c1)
	pc.hand_manager.add_card(c2)
	var errors: Array = []
	var error_cb := func(msg: String) -> void: errors.append(msg)
	Events.pattern_error_requested.connect(error_cb)
	var ok: bool = await pc.request_skill_cast([c1])
	_assert_true("只选一张缝合牌被拒绝", not ok)
	_assert_true("缝合牌拒绝时发出牌型提示", errors.has("缝合牌不能单独打出，需再选一张缝合牌"))
	var c3 = CardInstance.from_template(SPADES_A)
	c3.rank = 5
	CARD_STATUS_SERVICE.apply(c3, data)
	pc.hand_manager.add_card(c3)
	var ok2: bool = await pc.request_skill_cast([c1])
	_assert_true("手牌有三张缝合牌时只选一张仍被拒绝", not ok2)
	_assert_true("缝合牌仍在手牌", pc.hand_manager.get_cards().size() == 3)
	Events.pattern_error_requested.disconnect(error_cb)
	pc.free()


func _make_mite(battle: Node, idx: int, max_hp: int, hp: int) -> FakeCtrl:
	var holder := Node2D.new()
	holder.name = "Enemy_%d" % idx
	battle.add_child(holder)
	var c := FakeCtrl.new()
	c.name = "EnemyController"
	c._enemy_index = idx
	c.data = EnemyData.new()
	c.data.id = "silk_knot_mite"
	c.life = ENEMY_LIFE.new()
	c.life.name = "LifeComponent"
	c.life.max_hp = max_hp
	holder.add_child(c.life)
	holder.add_child(c)
	c.life.current_hp = hp
	c.block = BLOCK_COMPONENT.new()
	c.block.name = "BlockComponent"
	holder.add_child(c.block)
	return c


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
