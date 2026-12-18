extends RefCounted

# =========================================================
# 奖励详情 Builder (Demo 1.9-P3)
# 职责：奖励 bundle 的固定部分 → DetailPayload
# =========================================================

const PAYLOAD := preload("res://Core/Details/detail_payload.gd")
const ICONS := preload("res://Core/Details/detail_icon_registry.gd")


static func build_fixed(bundle: Dictionary) -> RefCounted:
	var p = PAYLOAD.new()
	p.title = "固定奖励"
	p.subtitle = "战斗胜利后自动发放"
	p.type_label = "奖励"
	p.icon = ICONS.generic_icon()

	var gold := int(bundle.get("gold", 0))
	if gold > 0:
		p.add_stat("金币", str(gold))

	var card_lines: Array[String] = []
	for c in bundle.get("cards", []):
		if c is CardData:
			card_lines.append("%s %s" % [str(c.get_short_text()), str(c.display_name)])
	p.add_section("卡牌", card_lines)

	var skill_lines: Array[String] = []
	for s in bundle.get("skills", []):
		if s is Skill:
			skill_lines.append(str(s.skill_name))
	p.add_section("技能", skill_lines)

	var buff_lines: Array[String] = []
	for b in bundle.get("buffs", []):
		if b is BattleBuffData:
			buff_lines.append("%s（%d 场）" % [str(b.buff_name), int(b.duration_battles)])
	p.add_section("BUFF", buff_lines)

	p.description = "固定奖励不需要选择，确认或跳过时直接结算。"
	return p
