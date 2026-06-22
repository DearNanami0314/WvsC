class_name UIChoiceProvider
extends ChoiceProviderBase

# =========================================================
# UI 选择 provider (Demo 0.7, 游戏运行时)
# 职责：按 request.ui 路由到不同 UI
#   - "overlay"(默认): ChoiceOverlay 弹窗列表（一级选/销毁选牌）
#   - "hand_select": 手牌区点选高亮（受伤弃手牌，复用弃牌阶段交互）
# =========================================================

var _overlay: ChoiceOverlay
var _hand_ui: Node


func setup(overlay: ChoiceOverlay, hand_ui: Node = null) -> void:
	_overlay = overlay
	_hand_ui = hand_ui


func request_choice(request: Dictionary) -> Dictionary:
	var ui_mode: String = str(request.get("ui", "overlay"))

	if ui_mode == "hand_select":
		return await _request_hand_select(request)

	if _overlay == null:
		push_error("[UIChoiceProvider] 无 overlay")
		return {"cancelled": true, "ids": [], "payloads": []}
	return await _overlay.present(request)


## 手牌区选牌：委托 HandUI.select_cards_async，返回选中的卡牌
func _request_hand_select(request: Dictionary) -> Dictionary:
	if _hand_ui == null or not _hand_ui.has_method("select_cards_async"):
		push_error("[UIChoiceProvider] 无 hand_ui 或不支持 select_cards_async")
		return {"cancelled": true, "ids": [], "payloads": []}

	var min_n: int = int(request.get("min", 1))
	var max_n: int = int(request.get("max", 1))
	var prompt: String = str(request.get("title", "选择手牌"))

	var cards: Array = await _hand_ui.select_cards_async(min_n, max_n, prompt)
	return {"cancelled": false, "ids": [], "payloads": cards}