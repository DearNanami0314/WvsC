class_name SkillData
extends Resource

# =========================================================
# 技能数据（Demo 0.3 Phase 2）
# 职责：描述“牌型 -> 技能 -> 效果列表”的技能模板
# =========================================================

const PatternTypesScript = preload("res://Core/Pattern/pattern_types.gd")

enum TargetType {
	NONE,
	SELF,
	PLAYER,
	SINGLE_ENEMY,
	ALL_ENEMIES,
}

@export_group("Skill Attributes")
@export var id: String = ""
@export var skill_name: String
@export_multiline var description: String
@export var pattern_type: PatternTypes.Type = PatternTypesScript.Type.INVALID
@export var target_type: TargetType = TargetType.SINGLE_ENEMY

@export_group("Skill Effects")
@export var effects: Array = []


func get_target_type_key() -> String:
	match target_type:
		TargetType.SELF:
			return "self"
		TargetType.PLAYER:
			return "player"
		TargetType.SINGLE_ENEMY:
			return "single_enemy"
		TargetType.ALL_ENEMIES:
			return "all_enemies"
		_:
			return "none"
