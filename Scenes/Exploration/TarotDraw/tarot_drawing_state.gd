class_name TarotDrawingState
extends TarotDrawState

# =========================================================
# 抽牌状态 (Demo 1.4)
# 职责：调用控制器抽牌（首抽 3 / 后续 1+2），播放翻牌 VFX，然后进入 SelectingState
# =========================================================


func enter(_msg: Dictionary = {}) -> void:
	_run()


func _run() -> void:
	if controller == null:
		transition_requested.emit(TarotDrawStateMachine.STATE_IDLE, {})
		return
	await controller.begin_draw()
	if controller == null or not controller.is_state_current(self):
		return
	transition_requested.emit(TarotDrawStateMachine.STATE_SELECTING, {})
