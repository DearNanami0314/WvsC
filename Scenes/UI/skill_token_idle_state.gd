class_name SkillTokenIdleState
extends "res://Scenes/UI/skill_token_state.gd"

# =========================================================
# 技能 Token 待机状态
# 职责：根据目标类型决定直接施放或进入选敌
# =========================================================


func request_cast() -> void:
	if skill_token_ui == null or not skill_token_ui.can_cast_current_skill():
		return

	if skill_token_ui.get_current_target_type() == "single_enemy":
		transition_requested.emit(&"TargetingState", {})
		return

	skill_token_ui.cast_current_skill()
