extends RefCounted

# =========================================================
# 塔罗牌详情 Builder (Demo 1.9-P3)
# 职责：TarotCard → DetailPayload
# 说明：只展示当前已翻出/可见的塔罗信息；不读取未翻牌堆
# =========================================================

const PAYLOAD := preload("res://Core/Details/detail_payload.gd")
const ICONS := preload("res://Core/Details/detail_icon_registry.gd")
const NODE_INDEX := preload("res://Core/Run/node_index.gd")


static func build(card) -> RefCounted:
	var p = PAYLOAD.new()
	if card == null:
		p.title = "空塔罗牌"
		p.description = "没有可显示的塔罗牌。"
		return p

	p.title = str(card.display_name) if not str(card.display_name).is_empty() else str(card.card_id)
	p.subtitle = "塔罗 · %s" % ("节点牌" if int(card.card_type) == TarotCard.CardType.NODE else "效果牌")
	p.type_label = "塔罗"
	p.icon = card.art_texture if card.art_texture != null else ICONS.generic_icon()

	p.add_stat("类型", "节点牌" if int(card.card_type) == TarotCard.CardType.NODE else "效果牌")
	if int(card.major_arcana_index) >= 0:
		p.add_stat("大阿尔卡那", str(int(card.major_arcana_index)))
	p.add_stat("剧情牌", "是" if bool(card.is_story) else "否")
	if not card.tags.is_empty():
		p.add_stat("标签", ", ".join(card.tags))

	if int(card.card_type) == TarotCard.CardType.NODE:
		p.add_section("节点链", [
			"入口节点：%s" % (str(card.entry_node_id) if not str(card.entry_node_id).is_empty() else "?"),
			"全局节点数：%d" % NODE_INDEX.all_ids().size(),
		])
	else:
		var effect_type := ""
		var effect_params := {}
		if card.tarot_effect != null:
			effect_type = str(card.tarot_effect.effect_type)
			effect_params = card.tarot_effect.params
		p.add_section("塔罗效果", [
			"原语：%s" % (effect_type if not effect_type.is_empty() else "?"),
			"参数：%s" % str(effect_params),
		])

	if card.on_reveal_effect != null:
		p.add_section("翻牌时效果", ["已配置翻牌触发效果（金币/生命/牌组/环境等）。"])
	if not card.on_reveal_manipulations.is_empty():
		var lines: Array[String] = []
		for cfg in card.on_reveal_manipulations:
			if cfg == null:
				continue
			var m := str(cfg.params.get("manipulation_type", "?"))
			lines.append(m)
		p.add_section("翻牌操控", lines)

	if card.reward_profile != null:
		p.add_section("战斗奖励档案", [str(card.reward_profile.display_name)])

	var desc := str(card.description).strip_edges()
	p.description = desc if not desc.is_empty() else "该塔罗牌暂无详细描述。"
	p.footer = "card_id: %s" % str(card.card_id)
	return p
