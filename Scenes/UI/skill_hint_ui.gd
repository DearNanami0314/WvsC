class_name SkillHintUI
extends Label

const DETAIL_HOVER := preload("res://Core/Details/detail_hover.gd")
const SKILL_DETAIL := preload("res://Core/Details/builders/skill_detail_builder.gd")

var _skill_name: String = ""


func _ready() -> void:
	text = "当前技能：无"
	Events.skill_preview_updated.connect(_on_skill_preview_updated)
	DETAIL_HOVER.attach(self, func():
		return SKILL_DETAIL.build_from_name(_skill_name, RunManager.character_stats)
	)


func _on_skill_preview_updated(_pattern_type: int, skill_name: String, _target_type: String, _cards: Array) -> void:
	_skill_name = skill_name
	text = "当前技能：%s" % (skill_name if not skill_name.is_empty() else "无")
