extends RefCounted

# =========================================================
# 卡牌状态详情 Builder (Demo 1.9-P1)
# 职责：卡牌上的 CardStatusInstance → DetailPayload
# 覆盖：封印、持续时间、层数、持有时范围、触发器
# =========================================================

const PAYLOAD := preload("res://Core/Details/detail_payload.gd")
const ICONS := preload("res://Core/Details/detail_icon_registry.gd")
const CARD_TRANSFORM := preload("res://Core/Cards/card_transform.gd")


## 一张牌上的全部卡牌状态（卡牌状态徽标悬停）
static func build(card) -> RefCounted:
	var p = PAYLOAD.new()
	if card == null:
		p.title = "卡牌状态"
		p.description = "没有可显示的卡牌。"
		return p

	var short_text := str(card.get_short_text()) if card.has_method("get_short_text") else str(card.id)
	p.title = "卡牌状态"
	p.subtitle = short_text
	p.type_label = "卡牌状态"
	p.icon = ICONS.card_status_icon()

	var statuses: Array = card.statuses if card is CardInstance else []
	if statuses.is_empty():
		p.description = "这张牌当前没有卡牌状态。"
		p.footer = "ID: %s" % str(card.id)
		return p

	var blocked := false
	var descriptions: Array[String] = []
	for st in statuses:
		if st == null or st.data == null:
			continue
		blocked = blocked or bool(st.data.play_blocked)
		descriptions.append(str(st.data.description))
		var lines: Array = []
		lines.append("类型：%s" % _disposition_name(int(st.data.disposition)))
		lines.append("持续时间：%s" % CARD_TRANSFORM.duration_to_string(int(st.duration)))
		lines.append("层数：%d" % int(st.stacks))
		lines.append("持有时范围：%s" % _scope_name(int(st.data.while_held_scope)))
		if st.data.play_blocked:
			lines.append("无法打出：牌型辨识时视为不存在。")
		var trigger_lines: Array = []
		for trigger in st.data.triggers:
			if trigger == null:
				continue
			trigger_lines.append("%s（%s，%d 个效果）" % [
				_event_name(int(trigger.event)),
				"之前" if int(trigger.timing) == 0 else "之后",
				trigger.effects.size(),
			])
		if not trigger_lines.is_empty():
			lines.append("触发器：")
			for tl in trigger_lines:
				lines.append("  · " + str(tl))
		p.add_section(str(st.data.status_name), lines)

	p.add_stat("状态数", str(statuses.size()))
	p.add_stat("封印", "是" if blocked else "否")
	p.description = "\n".join(descriptions)
	p.footer = "ID: %s" % str(card.id)
	return p


## 单个卡牌状态模板（测试 / 状态徽标单项用）
static func build_for_data(data, inst = null) -> RefCounted:
	var p = PAYLOAD.new()
	if data == null:
		p.title = "卡牌状态"
		p.description = "找不到卡牌状态数据。"
		return p

	p.title = str(data.status_name)
	p.subtitle = "卡牌状态 · %s" % _disposition_name(int(data.disposition))
	p.type_label = "卡牌状态"
	p.icon = ICONS.card_status_icon(data)

	var duration_text := str(data.duration_default)
	var stacks := 1
	if inst != null:
		duration_text = CARD_TRANSFORM.duration_to_string(int(inst.duration))
		stacks = int(inst.stacks)

	p.add_stat("持续时间", duration_text)
	p.add_stat("层数", str(stacks))
	p.add_stat("无法打出", "是" if bool(data.play_blocked) else "否")
	p.add_stat("持有时范围", _scope_name(int(data.while_held_scope)))

	var rules: Array = []
	rules.append("最大层数：%d" % int(data.max_stacks))
	rules.append("叠加方式：%s" % _stack_behavior_name(int(data.stack_behavior)))
	if bool(data.play_blocked):
		rules.append("牌型辨识时视为不存在，锁定牌留在手牌。")
	p.add_section("规则", rules)

	var trigger_lines: Array = []
	for trigger in data.triggers:
		if trigger == null:
			continue
		trigger_lines.append("%s（%s，%d 个效果）" % [
			_event_name(int(trigger.event)),
			"之前" if int(trigger.timing) == 0 else "之后",
			trigger.effects.size(),
		])
	p.add_section("触发器", trigger_lines)

	var desc := str(data.description).strip_edges()
	p.description = desc if not desc.is_empty() else "该卡牌状态暂无详细描述。"
	p.footer = str(data.id)
	if inst != null and not str(inst.source).is_empty():
		p.footer += " · 来源: %s" % str(inst.source)
	return p


# =========================================================
# 内部实现
# =========================================================

static func _disposition_name(value: int) -> String:
	var keys := CardStatusData.Disposition.keys()
	return str(keys[value]) if value >= 0 and value < keys.size() else "?"


static func _scope_name(value: int) -> String:
	var keys := CardStatusData.WhileHeldScope.keys()
	return str(keys[value]) if value >= 0 and value < keys.size() else "?"


static func _stack_behavior_name(value: int) -> String:
	var keys := CardStatusData.StackBehavior.keys()
	return str(keys[value]) if value >= 0 and value < keys.size() else "?"


static func _event_name(value: int) -> String:
	var keys := CardStatusTrigger.Event.keys()
	return str(keys[value]) if value >= 0 and value < keys.size() else "?"
