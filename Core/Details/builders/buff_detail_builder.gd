extends RefCounted

# =========================================================
# 战斗 BUFF 详情 Builder (Demo 1.9-P2)
# 职责：BattleBuffData + 剩余场数 → DetailPayload
# =========================================================

const PAYLOAD := preload("res://Core/Details/detail_payload.gd")
const ICONS := preload("res://Core/Details/detail_icon_registry.gd")
const BUFF_REGISTRY := preload("res://Generated/battle_buff_registry.gd")
const STATUS_REGISTRY := preload("res://Generated/status_registry.gd")


static func build_active(entry: Dictionary) -> RefCounted:
	var data = BUFF_REGISTRY.get_entry(str(entry.get("id", "")))
	return build(data, int(entry.get("remaining_battles", 0)))


static func build(data, remaining: int = -1) -> RefCounted:
	var p = PAYLOAD.new()
	if data == null:
		p.title = "未知 BUFF"
		p.description = "找不到 BUFF 数据。"
		return p

	p.title = str(data.buff_name)
	p.subtitle = "持续 BUFF" if remaining < 0 else "持续 BUFF · 剩余 %d 场" % remaining
	p.type_label = "BUFF"
	p.icon = ICONS.buff_icon(data)
	p.add_stat("基础持续", "%d 场" % int(data.duration_battles))
	if remaining >= 0:
		p.add_stat("当前剩余", "%d 场" % remaining)

	var status_lines: Array[String] = []
	for entry in data.pre_battle_statuses:
		if not (entry is Dictionary):
			continue
		var sid := str(entry.get("status_id", ""))
		var status_data = STATUS_REGISTRY.get_entry(sid)
		var name := str(status_data.status_name) if status_data != null else sid
		status_lines.append("%s ×%d" % [name, int(entry.get("stacks", 1))])
	p.add_section("每场战斗开始", status_lines)

	var modifier_lines: Array[String] = []
	for key in data.modifiers.keys():
		modifier_lines.append("%s：%s" % [str(key), str(data.modifiers[key])])
	p.add_section("属性修正", modifier_lines)

	var desc := str(data.description).strip_edges()
	p.description = desc if not desc.is_empty() else "该 BUFF 暂无详细描述。"
	p.footer = str(data.id)
	return p
