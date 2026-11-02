class_name TarotIdleState
extends TarotDrawState

# =========================================================
# 待机状态 (Demo 1.4 / 自动抽牌)
# 职责：显示视图，短暂停顿后自动进入 DrawingState（无需玩家点击）
#   - 用 _generation 防止旧协程在状态已切换后误触发
#   - controller.autostart_draw=false 时（测试用）不自动抽牌
# =========================================================

const AUTO_DRAW_DELAY := 0.4

var _generation := 0


func enter(_msg: Dictionary = {}) -> void:
	if controller == null:
		return
	_generation += 1
	var gen := _generation
	controller.show_view()
	controller.set_confirm_mode("none")
	_auto_draw(gen)


func exit() -> void:
	_generation += 1


func on_confirm_pressed() -> void:
	# 自动抽牌模式下手动触发仍可用作立即抽牌
	transition_requested.emit(TarotDrawStateMachine.STATE_DRAWING, {})


func _auto_draw(gen: int) -> void:
	await get_tree().create_timer(AUTO_DRAW_DELAY).timeout
	if gen != _generation:
		return
	if not controller.autostart_draw:
		return
	transition_requested.emit(TarotDrawStateMachine.STATE_DRAWING, {})
