class_name SkillResolver
extends RefCounted

const PATTERN_TYPES_SCRIPT := preload("res://Core/Pattern/pattern_types.gd")
const EFFECT_FACTORY_SCRIPT := preload("res://Core/Resolver/effect_factory.gd")
const SKILL_DATA_SCRIPT := preload("res://CustomResources/skill_data.gd")
const SKILL_SINGLE_SCRIPT := preload("res://Data/Skills/single_slash.tres")
const SKILL_PAIR_SCRIPT := preload("res://Data/Skills/pair_double_strike.tres")
const SKILL_THREE_SCRIPT := preload("res://Data/Skills/three_great_bash.tres")
const SKILL_STRAIGHT_SCRIPT := preload("res://Data/Skills/straight_storm_blade.tres")
const SKILL_FLUSH_SCRIPT := preload("res://Data/Skills/flush_element_burst.tres")
const SKILL_FULL_HOUSE_SCRIPT := preload("res://Data/Skills/full_house_iron_assault.tres")
const SKILL_FOUR_KIND_SCRIPT := preload("res://Data/Skills/four_kind_ruin_fist.tres")


# =========================================================
# 技能结算器（Demo 0.3 Phase 2）
# 职责：按“牌型 -> 技能 -> 效果”的调用链执行结算
# 备注：当前先使用字典型技能定义，后续可平滑切到 SkillData Resource
# =========================================================

var _effect_factory = EFFECT_FACTORY_SCRIPT.new()
var _skill_database: Dictionary = {
	PATTERN_TYPES_SCRIPT.Type.SINGLE: SKILL_SINGLE_SCRIPT,
	PATTERN_TYPES_SCRIPT.Type.PAIR: SKILL_PAIR_SCRIPT,
	PATTERN_TYPES_SCRIPT.Type.THREE_OF_A_KIND: SKILL_THREE_SCRIPT,
	PATTERN_TYPES_SCRIPT.Type.STRAIGHT: SKILL_STRAIGHT_SCRIPT,
	PATTERN_TYPES_SCRIPT.Type.FLUSH: SKILL_FLUSH_SCRIPT,
	PATTERN_TYPES_SCRIPT.Type.FULL_HOUSE: SKILL_FULL_HOUSE_SCRIPT,
	PATTERN_TYPES_SCRIPT.Type.FOUR_OF_A_KIND: SKILL_FOUR_KIND_SCRIPT,
}


# 批量结算已打出的牌
# 返回值用于 UI/规则层读取稳定结构
func resolve_played_cards(cards: Array, pattern_type: int, context: Dictionary = {}) -> Array:
	var results: Array = []
	if cards.is_empty():
		return results

	print("[SkillResolver] 开始结算：数量=%d, 牌型=%s" % [cards.size(), PATTERN_TYPES_SCRIPT.to_text(pattern_type)])
	var events_bus = _get_events_bus()
	if events_bus:
		events_bus.skill_resolve_started.emit(cards.duplicate(), pattern_type)

	var skill: SkillData = get_skill_for_pattern(pattern_type)
	var skill_name: String = skill.skill_name
	var pattern_text = PATTERN_TYPES_SCRIPT.to_text(pattern_type)
	var target_type = skill.get_target_type_key()
	var effect_definitions: Array = skill.effects
	var targets = _resolve_targets(target_type, context)
	var total_damage: int = 0
	var effect_results: Array = []

	for effect_definition in effect_definitions:
		var effect = _effect_factory.create_effect(effect_definition)
		if effect == null:
			continue

		var effect_type = _get_effect_type_key(effect_definition)
		var effect_amount = _get_effect_amount(effect_definition)
		if effect_type == "damage":
			total_damage += effect_amount

		effect.execute(targets, context)
		effect_results.append({
			"type": effect_type,
			"amount": effect_amount,
		})

	print("[SkillResolver] Detected %s, Triggered %s, Effects=%d, TotalDamage=%d" % [
		pattern_text,
		skill_name,
		effect_results.size(),
		total_damage,
	])

	var result = {
		"skill_id": skill.id,
		"pattern_type": pattern_type,
		"pattern_text": pattern_text,
		"target_type": target_type,
		"skill_name": skill_name,
		"damage": total_damage,
		"effects": effect_results,
		"cards": cards.duplicate(),
	}
	results.append(result)

	if events_bus:
		events_bus.skill_resolved.emit(pattern_type, skill_name, total_damage, cards.duplicate())

	if events_bus:
		events_bus.skill_resolve_finished.emit(cards.duplicate(), pattern_type, results.duplicate(true))
	print("[SkillResolver] 结算完成：数量=%d, 牌型=%s" % [cards.size(), PATTERN_TYPES_SCRIPT.to_text(pattern_type)])
	return results


func get_skill_for_pattern(pattern_type: int) -> SkillData:
	if _skill_database.has(pattern_type):
		return _skill_database[pattern_type]

	var unknown_skill: SkillData = SKILL_DATA_SCRIPT.new()
	unknown_skill.id = "unknown_skill"
	unknown_skill.skill_name = "Unknown Skill"
	unknown_skill.target_type = SkillData.TargetType.NONE
	unknown_skill.effects = []
	return unknown_skill


func _get_effect_type_key(effect_definition) -> String:
	if effect_definition is Resource and effect_definition.has_method("get_effect_type_key"):
		return effect_definition.get_effect_type_key()
	if effect_definition is Dictionary:
		return str(effect_definition.get("type", ""))
	return ""


func _get_effect_amount(effect_definition) -> int:
	if effect_definition is Resource and effect_definition.has_method("get_effect_type_key"):
		return int(effect_definition.amount)
	if effect_definition is Dictionary:
		return int(effect_definition.get("amount", 0))
	return 0


func _resolve_targets(target_type: String, context: Dictionary) -> Array:
	match target_type:
		"self":
			var player_controller = context.get("player_controller")
			return [player_controller] if player_controller != null else []
		"player":
			return [context.get("player_target", "player")]
		"single_enemy":
			var enemy_target = context.get("enemy_target")
			return [enemy_target] if enemy_target != null else []
		"all_enemies":
			var enemy_targets = context.get("enemy_targets", [])
			return enemy_targets if enemy_targets is Array else []
		_:
			return []


func _get_events_bus():
	var main_loop = Engine.get_main_loop()
	if main_loop == null:
		return null

	var root = main_loop.get("root")
	if root == null:
		return null

	if root.has_node("Events"):
		return root.get_node("Events")

	return null
