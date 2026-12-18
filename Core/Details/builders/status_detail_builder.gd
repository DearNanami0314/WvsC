extends RefCounted

# =========================================================
# 角色状态详情 Builder (Demo 1.9-P1)
# 职责：StatusData + 运行时 Status → DetailPayload
# 覆盖：层数、剩余回合、伤害类型、来源、叠加/衰减规则、触发器
# =========================================================

const PAYLOAD := preload("res://Core/Details/detail_payload.gd")
const ICONS := preload("res://Core/Details/detail_icon_registry.gd")
const STATUS_REGISTRY := preload("res://Generated/status_registry.gd")


static func build(target, status_id: String, status = null, stacks_override: int = 0) -> RefCounted:
	var p = PAYLOAD.new()
	if status_id == "block":
		p.title = "护甲"
		p.subtitle = "战斗资源 · 防御"
		p.type_label = "状态"
		p.icon = ICONS.status_icon("block")
		var block_value := int(stacks_override)
		if target != null:
			var bc = target.get_node_or_null("BlockComponent")
			if bc != null:
				block_value = int(bc.get("current_block"))
		p.add_stat("当前护甲", str(block_value))
		p.description = "护甲优先吸收伤害，在生命/牌堆结算之前扣除。"
		p.footer = "block"
		return p

	var data = status.data if status != null else STATUS_REGISTRY.get_entry(status_id)
	if data == null:
		p.title = status_id
		p.subtitle = "未知状态"
		p.type_label = "状态"
		p.icon = ICONS.status_icon(status_id)
		p.description = "找不到状态数据：%s" % status_id
		p.footer = status_id
		return p

	p.title = str(data.status_name)
	p.subtitle = "角色状态 · %s" % _disposition_name(int(data.disposition))
	p.type_label = "状态"
	p.icon = ICONS.status_icon(status_id)

	var stacks := int(status.current_stacks) if status != null else maxi(stacks_override, 1)
	p.add_stat("层数", str(stacks))

	if status != null:
		var remaining := int(status.remaining_turns)
		p.add_stat("持续时间", "常驻" if remaining < 0 else "剩余 %d 回合" % remaining)
		var dtype := str(status.damage_type_id)
		if dtype.is_empty():
			dtype = str(data.damage_type_id)
		if not dtype.is_empty():
			p.add_stat("伤害类型", DamageTypes.display_name(dtype))
		var source := _source_label(str(status.source_id))
		if not source.is_empty():
			p.add_stat("来源", source)

	p.add_stat("可驱散", "是" if bool(data.dispellable) else "否")

	var rules: Array = []
	rules.append("最大层数：%d" % int(data.max_stacks))
	rules.append("叠加方式：%s" % _stack_behavior_name(int(data.stack_behavior)))
	rules.append("聚合方式：%s" % _stack_aggregation_name(int(data.stack_aggregation)))
	if int(data.tick_decay) > 0:
		rules.append("周期触发后层数 -%d" % int(data.tick_decay))
	if bool(data.decays_caster_turn):
		rules.append("释放者回合开始 -1 层")
	if int(data.flat_damage_reduction) > 0:
		rules.append("每层固定减伤：%d" % int(data.flat_damage_reduction))
	p.add_section("规则", rules)

	var interaction := _damage_interaction_name(int(data.damage_interaction))
	if not interaction.is_empty():
		var dtype2 := str(data.damage_type_id)
		if status != null and not str(status.damage_type_id).is_empty():
			dtype2 = str(status.damage_type_id)
		var type_text := DamageTypes.display_name(dtype2) if not dtype2.is_empty() else "指定类型"
		p.add_section("伤害交互", ["%s：%s" % [interaction, type_text]])

	var trigger_lines: Array = []
	for trigger in data.triggers:
		if trigger == null:
			continue
		var timing_text := ""
		match int(trigger.trigger_type):
			0:
				timing_text = "周期 · %s" % str(trigger.event_name)
			1:
				timing_text = "反应 · %s" % str(trigger.signal_name)
			_:
				timing_text = "手动 · %s" % str(trigger.trigger_id)
		trigger_lines.append("%s（%d 个效果）" % [timing_text, trigger.effects.size()])
	p.add_section("触发器", trigger_lines)

	var desc := str(data.description).strip_edges()
	p.description = desc if not desc.is_empty() else "该状态暂无详细描述。"
	p.footer = status_id
	if status != null and not str(status.source_id).is_empty():
		p.footer += " · 来源: %s" % str(status.source_id)
	return p


# =========================================================
# 内部实现
# =========================================================

static func _source_label(source_id: String) -> String:
	if source_id.is_empty():
		return "常驻 / 无来源"
	if source_id.begins_with("trait:"):
		return "怪物词条"
	if source_id.begins_with("cardstatus:hand:"):
		return "卡牌持有"
	if source_id.begins_with("cardstatus:"):
		return "卡牌状态"
	if source_id.begins_with("hold:"):
		return "持有型卡牌"
	return source_id


static func _disposition_name(value: int) -> String:
	var keys := StatusData.Disposition.keys()
	return str(keys[value]) if value >= 0 and value < keys.size() else "?"


static func _stack_behavior_name(value: int) -> String:
	var keys := StatusData.StackBehavior.keys()
	return str(keys[value]) if value >= 0 and value < keys.size() else "?"


static func _stack_aggregation_name(value: int) -> String:
	var keys := StatusData.StackAggregation.keys()
	return str(keys[value]) if value >= 0 and value < keys.size() else "?"


static func _damage_interaction_name(value: int) -> String:
	match value:
		StatusData.DamageInteraction.WEAKNESS:
			return "弱点（受到该类型伤害 +X）"
		StatusData.DamageInteraction.RESISTANCE:
			return "抗力（受到该类型伤害 -X）"
		StatusData.DamageInteraction.IMMUNITY:
			return "免疫（无视该类型伤害）"
		_:
			return ""
