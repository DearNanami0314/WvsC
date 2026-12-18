extends RefCounted

# =========================================================
# 百科术语自动链接 (Demo 1.9-P4)
# 职责：把纯文本里的状态/卡牌状态/词条/概念名，替换成可点击 BBCode
# 用法：只处理纯文本，不要处理已经含 BBCode 的整段文本
# =========================================================

const CONCEPT_REGISTRY := preload("res://Generated/encyclopedia_registry.gd")
const STATUS_REGISTRY := preload("res://Generated/status_registry.gd")
const CARD_STATUS_REGISTRY := preload("res://Generated/card_status_registry.gd")
const TRAIT_REGISTRY := preload("res://Generated/enemy_trait_registry.gd")

static var _terms: Array = []
static var _built := false


static func link_plain(text: String) -> String:
	if text.is_empty():
		return text
	_build_terms()
	# 转义原文中的 BBCode 起始符，避免用户/数据文本里的 [b] 等被当成标签
	var work := text.replace("[", "[lb]")
	var replacements: Array = []
	var i := 0
	for entry in _terms:
		var term := str(entry.get("term", ""))
		if term.is_empty() or not work.contains(term):
			continue
		var token := "\u0001%d\u0001" % i
		work = work.replace(term, token)
		replacements.append({
			"token": token,
			"bbcode": "[b][url=%s]%s[/url][/b]" % [
				str(entry.get("uri", "")), term.replace("[", "[lb]")
			],
		})
		i += 1
	for item in replacements:
		work = work.replace(str(item.token), str(item.bbcode))
	return work


static func link(category: String, id: String, label: String) -> String:
	return "[b][url=encyclopedia://%s/%s]%s[/url][/b]" % [category, id, label.replace("[", "[lb]")]


static func _build_terms() -> void:
	if _built:
		return
	_built = true
	var seen := {}

	for id in CONCEPT_REGISTRY.all_entries().keys():
		var data = CONCEPT_REGISTRY.get_entry(str(id))
		if data == null:
			continue
		_add_term(seen, str(data.title), "concept/%s" % str(id))
		for kw in data.keywords:
			_add_term(seen, str(kw), "concept/%s" % str(id))

	for id in STATUS_REGISTRY.all_entries().keys():
		var data = STATUS_REGISTRY.get_entry(str(id))
		if data == null:
			continue
		_add_term(seen, str(data.status_name), "status/%s" % str(id))

	for id in CARD_STATUS_REGISTRY.all_entries().keys():
		var data = CARD_STATUS_REGISTRY.get_entry(str(id))
		if data == null:
			continue
		_add_term(seen, str(data.status_name), "card_status/%s" % str(id))

	for id in TRAIT_REGISTRY.all_entries().keys():
		var data = TRAIT_REGISTRY.get_entry(str(id))
		if data == null:
			continue
		_add_term(seen, str(data.trait_name), "trait/%s" % str(id))

	_terms.sort_custom(func(a, b):
		return str(a.get("term", "")).length() > str(b.get("term", "")).length()
	)


static func _add_term(seen: Dictionary, term: String, uri: String) -> void:
	var t := term.strip_edges()
	if t.length() < 2 or seen.has(t):
		return
	seen[t] = true
	_terms.append({"term": t, "uri": "encyclopedia://" + uri})
