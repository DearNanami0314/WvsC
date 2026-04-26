class_name SkillTokenStateMachine
extends Node

# =========================================================
# 技能 Token 状态机
# 职责：管理 Idle / Targeting 两个交互状态
# =========================================================

@export var initial_state: Node

var current_state: Node
var states: Dictionary = {}
var skill_token_ui


func _ready() -> void:
	for child in get_children():
		var state = child
		if state == null:
			continue

		states[child.name] = state
		state.transition_requested.connect(_on_transition_requested)
		if skill_token_ui != null:
			state.skill_token_ui = skill_token_ui

	if initial_state == null:
		initial_state = get_child(0)

	if initial_state != null:
		current_state = initial_state
		current_state.enter()


func setup(owner_ui) -> void:
	skill_token_ui = owner_ui
	for child in get_children():
		var state = child
		if state:
			state.skill_token_ui = owner_ui


func request_cast() -> void:
	if current_state:
		current_state.request_cast()


func handle_input(event: InputEvent) -> void:
	if current_state:
		current_state.handle_input(event)


func transition_to(state_name: StringName, msg: Dictionary = {}) -> void:
	if not states.has(state_name):
		return

	if current_state:
		current_state.exit()

	current_state = states[state_name]
	current_state.enter(msg)


func _on_transition_requested(state_name: StringName, msg: Dictionary = {}) -> void:
	transition_to(state_name, msg)
