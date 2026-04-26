class_name EffectData
extends Resource

# =========================================================
# 效果数据（Demo 0.3 Phase 2）
# 职责：描述一个技能中的单个效果项
# =========================================================


enum EffectType {
	DAMAGE,
	BLOCK,
	STRIP_BLOCK,
	HEAL,
	DRAW,
	BUFF_DRAW,
}


@export_group("Effect Attributes")
@export var effect_type: EffectType = EffectType.DAMAGE
@export var amount: int = 0
@export_multiline var description: String = ""


func get_effect_type_key() -> String:
	match effect_type:
		EffectType.DAMAGE:
			return "damage"
		EffectType.BLOCK:
			return "block"
		EffectType.STRIP_BLOCK:
			return "strip_block"
		EffectType.HEAL:
			return "heal"
		EffectType.DRAW:
			return "draw"
		EffectType.BUFF_DRAW:
			return "buff_draw"
		_:
			return ""
