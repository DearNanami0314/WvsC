extends Node

# =========================================================
# 扑击：第一段钝击；未被护盾挡下时，同类型其他怪物追击穿刺
# =========================================================

const POUNCE := preload("res://Core/Effects/pounce_effect.gd")
const ENEMY_SKILLS := preload("res://Generated/enemy_skill_registry.gd")
const ENEMY_DATA := preload("res://CustomResources/enemy_data.gd")
const LIFE := preload("res://Core/Components/enemy_life_component.gd")
const BLOCK := preload("res://Core/Components/block_component.gd")
const BATTLE_LOG := preload("res://Core/Log/battle_log.gd")

var _failures := 0


func _ready() -> void:
	Log.d("[test_pounce] ====== START ======")
	await _test_unblocked_follow_up()
	await _test_blocked_no_follow_up()
	await _test_other_type_no_follow_up()
	_test_skill_data()
	Log.d("[test_pounce] ====== END ======")
	if _failures > 0:
		Log.d("[test_pounce] FAIL: %d case(s)" % _failures)
		get_tree().quit(1)
		return
	Log.d("[test_pounce] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _test_unblocked_follow_up() -> void:
	var battle := _make_battle()
	var caster := _make_controller(battle, 0, "spider")
	var ally := _make_controller(battle, 1, "spider")
	var target := _make_controller(battle, 2, "victim")
	battle.ctrls = [caster, ally, target]
	target.life.max_hp = 5
	target.life.current_hp = 5

	await _run(battle, caster, target)

	_assert_eq("未格挡：目标受到 1 钝击 + 1 穿刺", str(target.life.current_hp), "3")
	_assert_eq("未格挡：施法者自身不追击", str(caster.life.current_hp), "5")
	_assert_eq("未格挡：异类型目标不被当作友军", str(ally.life.current_hp), "5")
	var entries := battle.battle_log.entries_this_turn("damage_dealt")
	_assert_eq("未格挡：记录两条伤害", str(entries.size()), "2")
	_assert_eq("第一段伤害来源=施法者", str(entries[0].get("params", {}).get("source", "")), "enemy_0")
	_assert_eq("追击伤害来源=追击怪物", str(entries[1].get("params", {}).get("source", "")), "enemy_1")


func _test_blocked_no_follow_up() -> void:
	var battle := _make_battle()
	var caster := _make_controller(battle, 0, "spider")
	var ally := _make_controller(battle, 1, "spider")
	var target := _make_controller(battle, 2, "victim")
	battle.ctrls = [caster, ally, target]
	target.life.max_hp = 5
	target.life.current_hp = 5
	target.block.add_block(1)

	await _run(battle, caster, target)

	_assert_eq("被格挡：护盾吸收第一段", str(target.block.current_block), "0")
	_assert_eq("被格挡：不追击，生命不变", str(target.life.current_hp), "5")
	var entry := battle.battle_log.last_entry("damage_dealt")
	var params: Dictionary = entry.get("params", {})
	_assert_eq("被格挡：战斗记录 final_amount=0", str(params.get("final_amount", "")), "0")


func _test_other_type_no_follow_up() -> void:
	var battle := _make_battle()
	var caster := _make_controller(battle, 0, "spider")
	var ally := _make_controller(battle, 1, "wolf")
	var target := _make_controller(battle, 2, "victim")
	battle.ctrls = [caster, ally, target]
	target.life.max_hp = 5
	target.life.current_hp = 5

	await _run(battle, caster, target)

	_assert_eq("异类型友军不追击", str(target.life.current_hp), "4")
	_assert_eq("异类型友军不受伤", str(ally.life.current_hp), "5")


func _test_skill_data() -> void:
	var skill = ENEMY_SKILLS.get_entry("pounce")
	_assert_true("pounce registered", skill != null)
	if skill == null:
		return
	_assert_eq("pounce single", str(skill.pattern_type), "1")
	_assert_eq("pounce targets player", str(skill.target_type), "2")
	_assert_eq("pounce effect count", str(skill.effects.size()), "1")
	if skill.effects.is_empty():
		return
	_assert_true("pounce effect script", str(skill.effects[0].effect_script_path).ends_with("pounce_effect.gd"))
	_assert_eq("pounce first damage", str(skill.effects[0].params.get("amount", 0)), "1")
	_assert_eq("pounce first type", str(skill.effects[0].params.get("damage_type", "")), "blunt")
	_assert_eq("pounce ally damage", str(skill.effects[0].params.get("ally_amount", 0)), "1")
	_assert_eq("pounce ally type", str(skill.effects[0].params.get("ally_damage_type", "")), "pierce")


func _run(battle, caster, target) -> void:
	var effect = POUNCE.new()
	effect.setup({
		"amount": 1,
		"damage_type": "blunt",
		"ally_amount": 1,
		"ally_damage_type": "pierce",
	})
	await effect.execute({
		"battle_controller": battle,
		"enemy_controller": caster,
		"source_node": caster,
		"source": "enemy_0",
		"targets": [target],
	})


func _make_battle() -> FakeBattle:
	var b := FakeBattle.new()
	b.name = "FakeBattle"
	add_child(b)
	b.battle_log = BATTLE_LOG.new()
	b.battle_log.name = "BattleLog"
	b.add_child(b.battle_log)
	b.battle_log.begin_battle()
	return b


func _make_controller(battle: Node, idx: int, type_id: String) -> FakeCtrl:
	var c := FakeCtrl.new()
	c.name = "Enemy_%d" % idx
	c._enemy_index = idx
	c.data = ENEMY_DATA.new()
	c.data.type = type_id
	c.life = LIFE.new()
	c.life.name = "LifeComponent"
	c.life.max_hp = 5
	c.add_child(c.life)
	c.block = BLOCK.new()
	c.block.name = "BlockComponent"
	c.add_child(c.block)
	battle.add_child(c)
	return c


func _assert_true(label: String, value: bool) -> void:
	if value:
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


class FakeBattle extends Node:
	var ctrls: Array = []
	var battle_log: BattleLog

	func get_enemy_controllers() -> Array:
		return ctrls


class FakeCtrl extends Node:
	var data: EnemyData
	var life: EnemyLifeComponent
	var block: BlockComponent
	var _enemy_index := 0

	func get_enemy_data() -> EnemyData:
		return data
