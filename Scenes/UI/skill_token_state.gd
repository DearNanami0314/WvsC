class_name SkillTokenState
extends Node

# =========================================================
# 技能 Token 状态基类
# 职责：为 SkillTokenStateMachine 提供统一状态接口
# =========================================================

signal transition_requested(state_name: StringName, msg: Dictionary)

var skill_token_ui


func enter(_msg: Dictionary = {}) -> void:
	pass


func exit() -> void:
	pass


func request_cast() -> void:
	pass


func handle_input(_event: InputEvent) -> void:
	pass
