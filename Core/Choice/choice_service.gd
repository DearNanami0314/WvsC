extends Node

# =========================================================
# 通用选择服务 (Demo 0.7, Autoload 单例名: ChoiceService)
# 职责：任何需要"展示选项→玩家选择→回传"的系统统一入口
#       通过可注入 provider 解耦 UI（游戏用 UIChoiceProvider，测试用 AutoChoiceProvider）
# 注意：不使用 class_name，避免与 autoload 单例名冲突
#
# request 字典格式:
#   {
#     "title": String, "prompt": String,
#     "mode": "single"|"multi", "min": int, "max": int,
#     "cancelable": bool,
#     "options": [ {"id": String, "label": String, "desc": String,
#                   "enabled": bool, "payload": Variant}, ... ],
#   }
# result 字典格式:
#   { "cancelled": bool, "ids": Array[String], "payloads": Array }
# =========================================================

var _provider: Node
var _busy := false


func install_provider(provider: Node) -> void:
	_provider = provider


func has_provider() -> bool:
	return _provider != null


## 请求一次选择（协程，调用方需 await）
## 一次只处理一个请求，重入直接返回取消结果
func request_choice(request: Dictionary) -> Dictionary:
	if _provider == null:
		push_warning("[ChoiceService] 无 provider，返回取消")
		return {"cancelled": true, "ids": [], "payloads": []}
	if _busy:
		push_warning("[ChoiceService] 已有选择进行中，拒绝重入")
		return {"cancelled": true, "ids": [], "payloads": []}

	_busy = true
	var result: Dictionary = await _provider.request_choice(request)
	_busy = false
	return result