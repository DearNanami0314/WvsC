class_name UIChoiceProvider
extends ChoiceProviderBase

# =========================================================
# UI 选择 provider (Demo 0.7, 游戏运行时)
# 职责：持有 ChoiceOverlay 实例，把 request 委托给它，await 玩家选择
# 用法：BattleController 创建并 install 到 ChoiceService
# =========================================================

var _overlay: ChoiceOverlay


func setup(overlay: ChoiceOverlay) -> void:
	_overlay = overlay


func request_choice(request: Dictionary) -> Dictionary:
	if _overlay == null:
		push_error("[UIChoiceProvider] 无 overlay")
		return {"cancelled": true, "ids": [], "payloads": []}
	return await _overlay.present(request)