extends RefCounted

# =========================================================
# 技能详情 Builder (Demo 1.9-P2)
# 职责：Skill / EnemySkill → DetailPayload
# 覆盖：牌型、目标、稀有度、槽位、当前槽位技能、效果列表
# =========================================================

const PAYLOAD := preload("res://Core/Details/detail_payload.gd")
const ICONS := preload("res://Core/Details/detail_icon_registry.gd")


static func build(skill, stats = null) -> RefCounted:
	var p = PAYLOAD.new()
	if skill == null:
		p.title = "未知技能"
		p.description = "找不到技能数据。"
		return p

	p.title = str(skill.skill_name) if not str(skill.skill_name).is_empty() else str(skill.id)
	p.subtitle = "%s · %s" % [_pattern_text(int(skill.pattern_type)), _target_text(int(skill.target_type))]
	p.type_label = "技能"
	p.icon = ICONS.skill_icon(skill)

	p.add_stat("牌型", _pattern_text(int(skill.pattern_type)))
	p.add_stat("目标", _target_text(int(skill.target_type)))
	p.add_stat("稀有度", _rarity_text(int(skill.rarity)))
	var slot := str(skill.get_slot_name()) if skill.has_method("get_slot_name") else ""
	if not slot.is_empty():
		p.add_stat("槽位", slot)
		if stats != null and stats.get("skill_slots") != null:
			var current = stats.skill_slots.get(slot)
			if current != null and current != skill:
				p.add_stat("当前槽位技能", str(current.skill_name))
	if skill.get("priority") != null:
		p.add_stat("优先级", str(int(skill.get("priority"))))

	var effect_lines: Array[String] = []
	for cfg in skill.effects:
		if cfg == null:
			continue
		var path := str(cfg.effect_script_path)
		if not path.is_empty():
			effect_lines.append(path.get_file())
	p.add_section("效果", effect_lines)

	var desc := str(skill.description).strip_edges()
	p.description = desc if not desc.is_empty() else "该技能暂无详细描述。"
	p.footer = "ID: %s" % str(skill.id)
	return p


static func build_from_name(skill_name: String, stats = null) -> RefCounted:
	return build(find_by_name(skill_name, stats), stats)


static func find_by_name(skill_name: String, stats = null):
	if skill_name.is_empty():
		return null
	if stats != null:
		for s in stats.skills:
			if s is Skill and (str(s.skill_name) == skill_name or str(s.id) == skill_name):
				return s
	for s in SkillLibrary.all():
		if s is Skill and (str(s.skill_name) == skill_name or str(s.id) == skill_name):
			return s
	return null


# =========================================================
# 内部实现
# =========================================================

static func _pattern_text(value: int) -> String:
	var keys := PatternTypes.Type.keys()
	return str(keys[value]) if value >= 0 and value < keys.size() else "?"


static func _target_text(value: int) -> String:
	var keys := Skill.TargetType.keys()
	return str(keys[value]) if value >= 0 and value < keys.size() else "?"


static func _rarity_text(value: int) -> String:
	var keys := Skill.Rarity.keys()
	return str(keys[value]) if value >= 0 and value < keys.size() else "?"
