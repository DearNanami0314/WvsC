class_name TarotEffectSelectingState
extends TarotDrawState

# =========================================================
# 效果二次选择状态 (Demo 1.4)
# 职责：处理需要交互的原语（命运之轮三选一）
#   - controller.run_wheel_selection() 内部 await ChoiceService
#   - 完成后回 IdleState
# =========================================================


func enter(_msg: Dictionary = {}) -> void:
	_run()


func _run() -> void:
	if controller == null:
		transition_requested.emit(TarotDrawStateMachine.STATE_IDLE, {})
		return
	await controller.run_wheel_selection()
	if controller == null or not controller.is_state_current(self):
		return
	transition_requested.emit(TarotDrawStateMachine.STATE_IDLE, {})
