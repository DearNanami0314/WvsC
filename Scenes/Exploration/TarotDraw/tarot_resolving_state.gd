class_name TarotResolvingState
extends TarotDrawState

# =========================================================
# 落定/结算状态 (Demo 1.4)
# 职责：
#   - 节点牌：加入路径 → 广播 tarot_node_selected → 由 ExplorationManager 接管进入节点
#   - 效果牌：执行 TarotEffectExecutor 原语 → 视需要进入 EffectSelectingState → 回 IdleState
# =========================================================


func enter(msg: Dictionary = {}) -> void:
	_run(str(msg.get("handle", "")))


func _run(handle: String) -> void:
	if controller == null or handle.is_empty():
		transition_requested.emit(TarotDrawStateMachine.STATE_IDLE, {})
		return
	var card: TarotCard = controller.find_card(handle)
	if card == null:
		push_warning("[TarotResolvingState] 未找到牌: %s" % handle)
		transition_requested.emit(TarotDrawStateMachine.STATE_IDLE, {})
		return

	if card.is_node_card():
		controller.apply_selection_to_path(handle)
		controller.play_resolve_vfx(card)
		controller.emit_node_selected(card)
		# 视图由 ExplorationManager 在进入节点时隐藏
		return

	# 效果牌
	await controller.resolve_effect(card, handle)
	if controller == null or not controller.is_state_current(self):
		return
	if controller.has_pending_wheel():
		transition_requested.emit(TarotDrawStateMachine.STATE_EFFECT_SELECTING, {})
	else:
		transition_requested.emit(TarotDrawStateMachine.STATE_IDLE, {})
