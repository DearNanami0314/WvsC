class_name CardStatusInstance
extends RefCounted

# =========================================================
# 卡牌状态运行时实例 (Demo 1.8-P2)
# 职责：CardInstance.statuses 中的一项
#   - data：状态模板
#   - duration：本实例的持续时间（CardTransform.Duration）
#   - stacks：层数
#   - source：施加来源（日志/调试）
# =========================================================

const CardTransformScript := preload("res://Core/Cards/card_transform.gd")

var data: CardStatusData = null
var duration: int = CardTransformScript.Duration.UNTIL_DISCARD
var stacks: int = 1
var source: String = ""


func to_dict() -> Dictionary:
	return {
		"id": data.id if data != null else "",
		"duration": CardTransformScript.duration_to_string(duration),
		"stacks": stacks,
		"source": source,
	}


static func from_dict(raw: Dictionary) -> CardStatusInstance:
	if not (raw is Dictionary):
		return null
	var status_id := str(raw.get("id", ""))
	var registry = _get_registry()
	if registry == null:
		return null
	var data = registry.get_entry(status_id)
	if not (data is CardStatusData):
		return null
	var inst := CardStatusInstance.new()
	inst.data = data
	inst.duration = CardTransformScript.duration_from_string(str(raw.get("duration", "until_discard")))
	inst.stacks = maxi(int(raw.get("stacks", 1)), 1)
	inst.source = str(raw.get("source", ""))
	return inst


## 延迟加载注册表：首次导入时注册表可能还没生成
static func _get_registry():
	var path := "res://Generated/card_status_registry.gd"
	return load(path) if ResourceLoader.exists(path) else null
