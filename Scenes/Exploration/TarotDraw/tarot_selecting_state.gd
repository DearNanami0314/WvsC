class_name TarotSelectingState
extends TarotDrawState

# =========================================================
# 三选一状态 (Demo 1.4)
# 职责：展示当前选项；若含重要剧情牌则锁定其余；等待玩家点击
# =========================================================


func enter(_msg: Dictionary = {}) -> void:
	if controller != null:
		controller.refresh_candidate_view()


func on_candidate_clicked(handle: String) -> void:
	if controller == null:
		return
	var priority: String = controller.get_priority_choice_id()
	if not priority.is_empty() and handle != priority:
		controller.flash_locked_hint()
		return
	transition_requested.emit(TarotDrawStateMachine.STATE_RESOLVING, {"handle": handle})
