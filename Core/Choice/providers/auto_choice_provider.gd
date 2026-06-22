class_name AutoChoiceProvider
extends ChoiceProviderBase

# =========================================================
# 自动选择 provider (Demo 0.7, 测试用)
# 职责：headless 测试时无需 UI，按预设策略自动应答
# 用法：
#   var p = AutoChoiceProvider.new()
#   p.strategy = "first_enabled"  # 或 "by_id" 配合 forced_ids
#   ChoiceService.install_provider(p)
# =========================================================

## 策略: "first_enabled"(选第一个可用) | "by_id"(用 forced_ids 队列)
var strategy: String = "first_enabled"
## by_id 策略下的预设选择队列（每次请求弹出一个）
var forced_ids: Array = []
## 记录每次请求（测试断言用）
var request_log: Array = []


func request_choice(request: Dictionary) -> Dictionary:
	request_log.append(request)
	var options: Array = request.get("options", [])
	var mode: String = str(request.get("mode", "single"))
	var min_n: int = int(request.get("min", 1))

	var picked_ids: Array = []
	var picked_payloads: Array = []

	if strategy == "by_id" and not forced_ids.is_empty():
		var forced = forced_ids.pop_front()
		var id_list: Array = forced if forced is Array else [forced]
		for opt in options:
			if str(opt.get("id", "")) in id_list and bool(opt.get("enabled", true)):
				picked_ids.append(opt.get("id"))
				picked_payloads.append(opt.get("payload"))
	else:
		# first_enabled: 单选取第一个可用；多选取前 min 个可用
		var need: int = 1 if mode == "single" else maxi(min_n, 1)
		for opt in options:
			if picked_ids.size() >= need:
				break
			if bool(opt.get("enabled", true)):
				picked_ids.append(opt.get("id"))
				picked_payloads.append(opt.get("payload"))

	return {"cancelled": false, "ids": picked_ids, "payloads": picked_payloads}