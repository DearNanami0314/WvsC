extends RefCounted

# =========================================================
# 百科服务 (Demo 1.9-P4)
# 职责：
#   - 统一 encyclopedia:// uri
#   - 百科目录 / 文章 BBCode
#   - 从现有状态/卡牌状态/词条注册表动态生成条目
# =========================================================

const CONCEPT_REGISTRY := preload("res://Generated/encyclopedia_registry.gd")
const STATUS_REGISTRY := preload("res://Generated/status_registry.gd")
const CARD_STATUS_REGISTRY := preload("res://Generated/card_status_registry.gd")
const TRAIT_REGISTRY := preload("res://Generated/enemy_trait_registry.gd")

const CONCEPT_BUILDER := preload("res://Core/Details/builders/encyclopedia_detail_builder.gd")
const STATUS_BUILDER := preload("res://Core/Details/builders/status_detail_builder.gd")
const CARD_STATUS_BUILDER := preload("res://Core/Details/builders/card_status_detail_builder.gd")
const TRAIT_BUILDER := preload("res://Core/Details/builders/trait_detail_builder.gd")
const TERM_LINKER := preload("res://Core/Details/term_linker.gd")


static func detail_for_uri(uri: String):
	if uri == "encyclopedia://index" or uri.is_empty():
		return null
	var raw := uri.trim_prefix("encyclopedia://")
	var parts := raw.split("/", false)
	if parts.size() < 2:
		return null
	var category := str(parts[0])
	var id := str(parts[1])
	match category:
		"concept":
			return CONCEPT_BUILDER.build(CONCEPT_REGISTRY.get_entry(id))
		"status":
			var sd = STATUS_REGISTRY.get_entry(id)
			return STATUS_BUILDER.build(null, id, sd.create_instance(1, -1)) if sd != null else null
		"card_status":
			return CARD_STATUS_BUILDER.build_for_data(CARD_STATUS_REGISTRY.get_entry(id))
		"trait":
			return TRAIT_BUILDER.build_one(TRAIT_REGISTRY.get_entry(id))
		_:
			return null


static func index_bbcode() -> String:
	var s := "[b][font_size=26]百科[/font_size][/b]\n\n"

	s += "[b][font_size=20]概念[/font_size][/b]\n"
	var concept_keys := CONCEPT_REGISTRY.all_entries().keys()
	concept_keys.sort()
	for id in concept_keys:
		var data = CONCEPT_REGISTRY.get_entry(str(id))
		if data != null:
			s += "· %s\n" % link("concept", str(id), str(data.title))
	s += "\n"

	s += "[b][font_size=20]状态[/font_size][/b]\n"
	var status_keys := STATUS_REGISTRY.all_entries().keys()
	status_keys.sort()
	for id in status_keys:
		var data = STATUS_REGISTRY.get_entry(str(id))
		if data != null:
			s += "· %s\n" % link("status", str(id), str(data.status_name))
	s += "\n"

	s += "[b][font_size=20]卡牌状态[/font_size][/b]\n"
	var cs_keys := CARD_STATUS_REGISTRY.all_entries().keys()
	cs_keys.sort()
	for id in cs_keys:
		var data = CARD_STATUS_REGISTRY.get_entry(str(id))
		if data != null:
			s += "· %s\n" % link("card_status", str(id), str(data.status_name))
	s += "\n"

	s += "[b][font_size=20]怪物词条[/font_size][/b]\n"
	var trait_keys := TRAIT_REGISTRY.all_entries().keys()
	trait_keys.sort()
	for id in trait_keys:
		var data = TRAIT_REGISTRY.get_entry(str(id))
		if data != null:
			s += "· %s\n" % link("trait", str(id), str(data.trait_name))
	return s


static func article_bbcode(uri: String) -> String:
	if uri == "encyclopedia://index" or uri.is_empty():
		return index_bbcode()
	var p = detail_for_uri(uri)
	if p == null:
		return "[color=#ff8080]未找到百科条目：%s[/color]\n\n%s" % [uri, index_bbcode()]

	var s := "[b][font_size=24]%s[/font_size][/b]\n" % str(p.title)
	if not str(p.subtitle).is_empty():
		s += "[color=#8fb6d9]%s[/color]\n" % str(p.subtitle)
	s += "\n"
	for row in p.stats:
		s += "[color=#8fa8bf]%s[/color]：%s\n" % [
			str(row.get("label", "")),
			TERM_LINKER.link_plain(str(row.get("value", ""))),
		]
	for section in p.sections:
		s += "\n[b][color=#6fb6e8]%s[/color][/b]\n" % str(section.get("title", ""))
		for line in section.get("lines", []):
			s += "· %s\n" % TERM_LINKER.link_plain(str(line))
	if not str(p.description).is_empty():
		s += "\n%s\n" % TERM_LINKER.link_plain(str(p.description))
	if not str(p.footer).is_empty():
		s += "\n[color=#6f8295]%s[/color]\n" % str(p.footer)
	s += "\n[url=encyclopedia://index]← 返回百科目录[/url]"
	return s


static func link(category: String, id: String, label: String) -> String:
	return TERM_LINKER.link(category, id, label)
