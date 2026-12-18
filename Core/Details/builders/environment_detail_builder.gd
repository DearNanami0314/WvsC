extends RefCounted

# =========================================================
# 天气 / 场地详情 Builder (Demo 1.9-P2)
# 职责：当前 EnvironmentData + 剩余轮数 → DetailPayload
# =========================================================

const PAYLOAD := preload("res://Core/Details/detail_payload.gd")
const ICONS := preload("res://Core/Details/detail_icon_registry.gd")


static func build_active(kind: int) -> RefCounted:
	var id := ""
	var remaining := -1
	if RunManager.run_state != null and RunManager.run_state.environment_state != null:
		var st = RunManager.run_state.environment_state
		id = str(st.active_id(kind))
		remaining = int(st.remaining(kind))
	return build(id, kind, remaining)


static func build(id: String, kind: int, remaining: int = -1) -> RefCounted:
	var p = PAYLOAD.new()
	var data = EnvironmentLibrary.get_entry(id)
	if data == null:
		p.title = id if not id.is_empty() else "未知环境"
		p.description = "找不到环境数据。"
		return p

	p.title = str(data.display_name)
	p.subtitle = "%s · %s" % [
		"天气" if kind == EnvironmentData.Kind.WEATHER else "场地",
		"常态" if remaining < 0 else "剩余 %d 轮" % remaining,
	]
	p.type_label = "环境"
	p.icon = ICONS.environment_icon(data)
	p.add_stat("类型", "天气" if kind == EnvironmentData.Kind.WEATHER else "场地")
	p.add_stat("默认持续", "无限" if int(data.default_duration) < 0 else str(int(data.default_duration)))
	p.add_stat("当前剩余", "常态" if remaining < 0 else str(remaining))

	var modifier_lines: Array[String] = []
	for key in data.modifiers.keys():
		var value = data.modifiers[key]
		if value is Dictionary:
			modifier_lines.append("%s：%s" % [str(key), JSON.stringify(value)])
		else:
			modifier_lines.append("%s：%s" % [str(key), str(value)])
	p.add_section("数值修正", modifier_lines)

	var trigger_lines: Array[String] = []
	for trigger in data.triggers:
		if trigger == null:
			continue
		var event_name := "?"
		var keys := EnvironmentTrigger.Event.keys()
		if int(trigger.event) >= 0 and int(trigger.event) < keys.size():
			event_name = str(keys[int(trigger.event)])
		var suffix := ""
		if not str(trigger.condition).strip_edges().is_empty():
			suffix = "（条件：%s）" % str(trigger.condition)
		trigger_lines.append("%s%s · %d 个效果" % [event_name, suffix, trigger.effects.size()])
	p.add_section("触发器", trigger_lines)

	var desc := str(data.description).strip_edges()
	p.description = desc if not desc.is_empty() else "该环境暂无详细描述。"
	p.footer = str(data.id)
	return p
