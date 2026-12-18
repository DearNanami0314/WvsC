extends Node

# =========================================================
# 受伤状态与弹刺技能
# =========================================================

const WOUNDED := preload("res://Data/Statuses/wounded.tres")
const ENEMY_SKILLS := preload("res://Generated/enemy_skill_registry.gd")
const STATUS_COMPONENT := preload("res://Core/Status/status_component.gd")
const BLOCK_COMPONENT := preload("res://Core/Components/block_component.gd")
const EFFECT_STACK := preload("res://Core/Resolver/effect_stack.gd")
const PLAYER_CONTROLLER := preload("res://Battle/player_controller.gd")
const PHASE := preload("res://Core/Turn/phase.gd")
const PATTERN_TYPES := preload("res://Core/Pattern/pattern_types.gd")

var _failures := 0


func _ready() -> void:
	Log.d("[test_wounded_status] ====== START ======")
	_test_status_data()
	_test_stacks_and_block_penalty()
	_test_skill_data()
	Log.d("[test_wounded_status] ====== END ======")
	if _failures > 0:
		Log.d("[test_wounded_status] FAIL: %d case(s)" % _failures)
		get_tree().quit(1)
		return
	Log.d("[test_wounded_status] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _test_status_data() -> void:
	_assert_true("wounded loaded", WOUNDED != null)
	if WOUNDED == null:
		return
	_assert_eq("wounded disposition negative", str(WOUNDED.disposition), str(1))
	_assert_true("wounded dispellable", WOUNDED.dispellable)
	_assert_eq("wounded stack", str(WOUNDED.stack_behavior), str(1))
	_assert_eq("wounded max stacks", str(WOUNDED.max_stacks), "99")
	_assert_eq("wounded no caster decay", str(WOUNDED.decays_caster_turn), "false")
	_assert_eq("wounded block loss per stack", str(WOUNDED.extra_block_loss_on_pattern_skill), "1")


func _test_stacks_and_block_penalty() -> void:
	var pc := PLAYER_CONTROLLER.new()
	pc.name = "Player"
	add_child(pc)

	var sc := STATUS_COMPONENT.new()
	sc.name = "StatusComponent"
	pc.add_child(sc)
	sc.setup(EFFECT_STACK.new(), pc, pc.deck_manager, PHASE.Side.PLAYER)

	var block := BLOCK_COMPONENT.new()
	block.name = "BlockComponent"
	pc.add_child(block)
	block.add_block(5)

	sc.apply_status(WOUNDED, 2)
	_assert_eq("wounded stacks", str(sc.get_status_stacks("wounded")), "2")
	_assert_eq("block loss scales with stacks", str(sc.get_extra_block_loss_on_pattern_skill()), "2")

	pc._apply_wounded_penalty(PATTERN_TYPES.Type.PAIR)
	_assert_eq("pair skill strips extra block", str(block.current_block), "3")

	pc._apply_wounded_penalty(PATTERN_TYPES.Type.SINGLE)
	_assert_eq("single skill does not strip", str(block.current_block), "3")

	pc.queue_free()


func _test_skill_data() -> void:
	var skill = ENEMY_SKILLS.get_entry("bone_spike")
	_assert_true("bone_spike registered", skill != null)
	if skill == null:
		return
	_assert_eq("bone_spike single", str(skill.pattern_type), str(1))
	_assert_eq("bone_spike targets player", str(skill.target_type), str(2))
	_assert_eq("bone_spike effect count", str(skill.effects.size()), "2")
	if skill.effects.size() < 2:
		return
	_assert_true("bone_spike damage effect", str(skill.effects[0].effect_script_path).ends_with("player_damage_effect.gd"))
	_assert_eq("bone_spike damage amount", str(skill.effects[0].params.get("amount", 0)), "1")
	_assert_eq("bone_spike damage type", str(skill.effects[0].params.get("damage_type", "")), "pierce")
	_assert_true("bone_spike status effect", str(skill.effects[1].effect_script_path).ends_with("apply_status_effect.gd"))
	_assert_eq("bone_spike status stacks", str(skill.effects[1].params.get("stacks", 0)), "1")
	var status_data = skill.effects[1].params.get("status_data", null)
	_assert_true("bone_spike applies wounded", status_data != null and status_data.id == "wounded")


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
