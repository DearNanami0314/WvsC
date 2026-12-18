extends RefCounted

# =========================================================
# 详情面板数据 (Demo 1.9-P1)
# 职责：把任意游戏对象转成 UI 可渲染的统一结构
# 说明：纯数据对象；不引用场景树，不直接操作 UI
# =========================================================

var title: String = ""
var subtitle: String = ""
var icon: Texture2D = null
var type_label: String = ""
var description: String = ""
var footer: String = ""
## [{label, value, tone}]
var stats: Array[Dictionary] = []
## [{title, lines: Array[String]}]
var sections: Array[Dictionary] = []


func add_stat(label: String, value: String, tone: String = "normal") -> void:
	stats.append({"label": label, "value": value, "tone": tone})


func add_section(section_title: String, lines: Array) -> void:
	if lines.is_empty():
		return
	var normalized: Array[String] = []
	for line in lines:
		normalized.append(str(line))
	sections.append({"title": section_title, "lines": normalized})


func is_empty() -> bool:
	return title.strip_edges().is_empty()
