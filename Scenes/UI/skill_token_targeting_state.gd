class_name SkillTokenTargetingState
extends "res://Scenes/UI/skill_token_state.gd"

# =========================================================
# 技能 Token 选敌状态
# 职责：拖拽技能 Token 到敌人并在释放时完成施法
# =========================================================


func enter(_msg: Dictionary = {}) -> void:
	if skill_token_ui == null:
		return

	skill_token_ui.begin_targeting()
	skill_token_ui.update_drag_position(skill_token_ui.get_global_mouse_position())


func exit() -> void:
	if skill_token_ui == null:
		return

	skill_token_ui.end_targeting()


func handle_input(event: InputEvent) -> void:
	if skill_token_ui == null:
		return

	if event is InputEventMouseMotion:
		skill_token_ui.update_drag_position(event.position)
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		transition_requested.emit(&"IdleState", {})
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		if skill_token_ui.cast_current_skill_to_point(event.position):
			transition_requested.emit(&"IdleState", {})
		return

	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		transition_requested.emit(&"IdleState", {})
