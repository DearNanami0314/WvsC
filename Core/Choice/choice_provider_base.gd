class_name ChoiceProviderBase
extends Node

# =========================================================
# 选择 provider 接口基类 (Demo 0.7)
# 子类实现 request_choice(request) -> result（可在内部 await）
# =========================================================


func request_choice(_request: Dictionary) -> Dictionary:
	push_error("[ChoiceProviderBase] request_choice() 必须被子类重写")
	return {"cancelled": true, "ids": [], "payloads": []}