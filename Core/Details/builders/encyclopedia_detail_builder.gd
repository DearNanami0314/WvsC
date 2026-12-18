extends RefCounted

# =========================================================
# 百科概念详情 Builder (Demo 1.9-P4)
# 职责：EncyclopediaEntry（concept）→ DetailPayload
# =========================================================

const PAYLOAD := preload("res://Core/Details/detail_payload.gd")
const ICONS := preload("res://Core/Details/detail_icon_registry.gd")


static func build(data) -> RefCounted:
	var p = PAYLOAD.new()
	if data == null:
		p.title = "未知概念"
		p.description = "找不到百科条目。"
		return p
	p.title = str(data.title)
	p.subtitle = "百科 · 概念"
	p.type_label = "概念"
	p.icon = ICONS.generic_icon()
	if not data.keywords.is_empty():
		p.add_stat("关键词", ", ".join(data.keywords))
	var lines: Array = []
	if not str(data.summary).is_empty():
		lines.append(str(data.summary))
	p.add_section("摘要", lines)
	var body := str(data.body).strip_edges()
	p.description = body if not body.is_empty() else str(data.summary)
	p.footer = "concept: %s" % str(data.id)
	return p
