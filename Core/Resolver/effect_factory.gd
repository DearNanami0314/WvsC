class_name EffectFactory
extends RefCounted

# =========================================================
# 效果工厂（Demo 0.3 Phase 2）
# 职责：按效果定义字典创建对应效果实例
# =========================================================

const DAMAGE_EFFECT_SCRIPT := preload("res://Core/Effects/damage_effect.gd")
const BLOCK_EFFECT_SCRIPT := preload("res://Core/Effects/block_effect.gd")
const STRIP_BLOCK_EFFECT_SCRIPT := preload("res://Core/Effects/strip_block_effect.gd")
const HEAL_EFFECT_SCRIPT := preload("res://Core/Effects/heal_effect.gd")
const DRAW_EFFECT_SCRIPT := preload("res://Core/Effects/draw_effect.gd")
const BUFF_DRAW_EFFECT_SCRIPT := preload("res://Core/Effects/buff_draw_effect.gd")
const EFFECT_DATA_SCRIPT := preload("res://CustomResources/effect_data.gd")


func create_effect(effect_definition):
	var effect_type = _get_effect_type_key(effect_definition)
	var effect = null

	match effect_type:
		"damage":
			effect = DAMAGE_EFFECT_SCRIPT.new()
		"block":
			effect = BLOCK_EFFECT_SCRIPT.new()
		"strip_block":
			effect = STRIP_BLOCK_EFFECT_SCRIPT.new()
		"heal":
			effect = HEAL_EFFECT_SCRIPT.new()
		"draw":
			effect = DRAW_EFFECT_SCRIPT.new()
		"buff_draw":
			effect = BUFF_DRAW_EFFECT_SCRIPT.new()
		_:
			push_warning("[EffectFactory] Unknown effect type: %s" % effect_type)
			return null

	effect.amount = _get_effect_amount(effect_definition)
	return effect


func _get_effect_type_key(effect_definition) -> String:
	if effect_definition == null:
		return ""

	if effect_definition is Resource and effect_definition.has_method("get_effect_type_key"):
		return effect_definition.get_effect_type_key()

	if effect_definition is Dictionary:
		return str(effect_definition.get("type", ""))

	return ""


func _get_effect_amount(effect_definition) -> int:
	if effect_definition == null:
		return 0

	if effect_definition is Resource and effect_definition.has_method("get_effect_type_key"):
		return int(effect_definition.amount)

	if effect_definition is Dictionary:
		return int(effect_definition.get("amount", 0))

	return 0
