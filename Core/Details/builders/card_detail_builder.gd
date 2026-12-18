extends RefCounted

# =========================================================
# 卡牌详情 Builder (Demo 1.9-P1)
# 职责：CardData / CardInstance → DetailPayload
# 覆盖：基础属性、特殊行为、变牌、卡牌状态、腐蚀
# =========================================================

const PAYLOAD := preload("res://Core/Details/detail_payload.gd")
const ICONS := preload("res://Core/Details/detail_icon_registry.gd")
const CARD_TRANSFORM := preload("res://Core/Cards/card_transform.gd")


static func build(card) -> RefCounted:
	var p = PAYLOAD.new()
	if card == null:
		p.title = "空卡牌"
		p.description = "没有可显示的卡牌。"
		return p

	var short_text := str(card.get_short_text()) if card.has_method("get_short_text") else str(card.id)
	var display_name := str(card.display_name)
	var title := display_name if not display_name.is_empty() and display_name != short_text else short_text
	p.title = title if not title.is_empty() else str(card.id)
	p.subtitle = "%s · %s" % [short_text, _card_type_name(int(card.card_type))]
	p.type_label = "卡牌"
	p.icon = ICONS.card_icon(card)

	p.add_stat("点数", str(int(card.rank)))
	p.add_stat("花色", _suit_name(int(card.suit)))
	p.add_stat("类型", _card_type_name(int(card.card_type)))
	p.add_stat("稀有度", _rarity_name(int(card.rarity)))
	if not card.tags.is_empty():
		p.add_stat("标签", ", ".join(card.tags))

	# 特殊行为
	var special = card.get("special")
	if special != null:
		var lines: Array = []
		if special.has_hold():
			lines.append("持有型：在牌库中时持续生效（牌库变化会重算）。")
		if special.has_trigger():
			var timing := "之前" if int(special.trigger_timing) == 0 else "之后"
			lines.append("被动型：作为非单张牌型打出时，在主技能%s触发。" % timing)
		if special.has_active():
			lines.append("主动型：单张打出时可选择特殊技能「%s」。" % str(special.active_label))
		p.add_section("特殊行为", lines)

	# 变牌
	if card is CardInstance and card.is_transformed():
		var lines: Array = []
		for t in card.transforms:
			if t == null:
				continue
			lines.append("%s（%s）" % [
				CARD_TRANSFORM.kind_to_string(int(t.kind)),
				CARD_TRANSFORM.duration_to_string(int(t.duration)),
			])
		p.add_section("变牌", lines)

	# 卡牌状态
	if card is CardInstance and not card.statuses.is_empty():
		var lines: Array = []
		for st in card.statuses:
			if st == null or st.data == null:
				continue
			lines.append("%s ×%d（%s）" % [
				str(st.data.status_name),
				int(st.stacks),
				CARD_TRANSFORM.duration_to_string(int(st.duration)),
			])
		p.add_section("卡牌状态", lines)

	var desc := str(card.description).strip_edges()
	p.description = desc if not desc.is_empty() else _default_description(card)
	p.footer = "ID: %s" % str(card.id)
	if card is CardInstance and not str(card.instance_id).is_empty():
		p.footer += " · 实例: %s" % str(card.instance_id)
	return p


# =========================================================
# 内部实现
# =========================================================

static func _default_description(card) -> String:
	if int(card.card_type) == CardData.CardType.NORMAL:
		return "普通牌：参与牌型识别，不携带特殊行为。"
	return "该卡牌暂无详细描述。"


static func _suit_name(suit: int) -> String:
	var names := ["黑桃", "红桃", "梅花", "方块"]
	return names[suit] if suit >= 0 and suit < names.size() else "?"


static func _card_type_name(card_type: int) -> String:
	var keys := CardData.CardType.keys()
	return str(keys[card_type]) if card_type >= 0 and card_type < keys.size() else "?"


static func _rarity_name(rarity: int) -> String:
	var keys := CardData.Rarity.keys()
	return str(keys[rarity]) if rarity >= 0 and rarity < keys.size() else "?"
