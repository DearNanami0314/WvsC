class_name SkillHintUI
extends Label

# =========================================================
# 技能提示 UI
# 职责：显示当前选牌解析出的技能名
# =========================================================


func _ready() -> void:
	text = "当前技能：无"
	Events.skill_preview_updated.connect(_on_skill_preview_updated)


func _on_skill_preview_updated(_pattern_type: int, skill_name: String, _target_type: String, _cards: Array) -> void:
	text = "当前技能：%s" % (skill_name if not skill_name.is_empty() else "无")
