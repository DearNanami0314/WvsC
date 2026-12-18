extends RefCounted

# =========================================================
# 怪物词条详情 Builder (Demo 1.9-P2)
# 职责：EnemyData.traits → DetailPayload / 文本行
# 说明：同一个词条按敌人实例参数显示（弱点 5 灼烧 / 混沌因子 12 等）
# =========================================================

const PAYLOAD := preload("res://Core/Details/detail_payload.gd")
const ICONS := preload("res://Core/Details/detail_icon_registry.gd")
const TRAIT_REGISTRY := preload("res://Generated/enemy_trait_registry.gd")
const TRAIT_DATA := preload("res://CustomResources/enemy_trait_data.gd")


static func build_all(enemy_data) -> RefCounted:
	var p = PAYLOAD.new()
	p.title = "怪物词条"
	p.subtitle = str(enemy_data.enemy_name) if enemy_data != null else "未知敌人"
	p.type_label = "词条"
	p.icon = ICONS.trait_icon()

	if enemy_data == null or enemy_data.traits.is_empty():
		p.description = "这个敌人没有词条。"
		return p

	for entry in enemy_data.traits:
		var id := ""
		var params := {}
		if entry is Dictionary:
			id = str(entry.get("id", ""))
			params = entry
		else:
			id = str(entry)
		if id.is_empty():
			continue
		var data = TRAIT_REGISTRY.get_entry(id)
		var name := str(data.trait_name) if data != null else id
		var lines: Array = []
		if data != null:
			lines.append("品质：" + TRAIT_DATA.rarity_name(int(data.rarity)))
		if data != null and not str(data.description).is_empty():
			lines.append(str(data.description))
		var param_lines := _param_lines(params)
		if not param_lines.is_empty():
			lines.append("参数：" + " / ".join(param_lines))
		if data != null and not str(data.handler).is_empty():
			lines.append("处理器：%s" % str(data.handler))
		p.add_section(name, lines)

	p.description = "词条是敌人的永久被动标签，不进入普通状态流。"
	return p


## 百科用：单个词条定义（不带敌人实例参数）
static func build_one(data, params: Dictionary = {}) -> RefCounted:
	var p = PAYLOAD.new()
	if data == null:
		p.title = "未知词条"
		p.description = "找不到词条数据。"
		return p
	p.title = str(data.trait_name)
	p.subtitle = "怪物词条"
	p.type_label = "词条"
	p.icon = ICONS.trait_icon(data)
	p.add_stat("品质", TRAIT_DATA.rarity_name(int(data.rarity)))
	if not str(data.handler).is_empty():
		p.add_stat("处理器", str(data.handler))
	var lines: Array = []
	if not str(data.description).is_empty():
		lines.append(str(data.description))
	var param_lines := _param_lines(params)
	if not param_lines.is_empty():
		lines.append("示例参数：" + " / ".join(param_lines))
	p.add_section("说明", lines)
	p.description = "词条是敌人的永久被动标签，不进入普通状态流。"
	p.footer = str(data.id)
	return p


## 供 EnemyDetailBuilder 复用：一行一个词条
static func trait_lines(enemy_data) -> Array[String]:
	var out: Array[String] = []
	if enemy_data == null:
		return out
	for entry in enemy_data.traits:
		var id := ""
		var params := {}
		if entry is Dictionary:
			id = str(entry.get("id", ""))
			params = entry
		else:
			id = str(entry)
		if id.is_empty():
			continue
		var data = TRAIT_REGISTRY.get_entry(id)
		var name := str(data.trait_name) if data != null else id
		var parts := _param_lines(params)
		if parts.is_empty():
			out.append(name)
		else:
			out.append("%s（%s）" % [name, " / ".join(parts)])
	return out


static func _param_lines(params: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if params.is_empty():
		return out
	for key in params.keys():
		if str(key) == "id":
			continue
		out.append("%s=%s" % [str(key), str(params[key])])
	return out
