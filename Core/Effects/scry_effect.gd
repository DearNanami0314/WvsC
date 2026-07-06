class_name ScryEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 检视效果 (Demo 0.95)
# 职责：展示就绪牌堆顶 X 张牌，让玩家选择 Y 张入手牌
# 来源：效果.md 三.2
# =========================================================


func execute(context: Dictionary) -> void:
	var scry_amount: int = int(params.get("amount", 3))
	var draw_amount: int = int(params.get("draw", 0))

	var deck_mgr: Node = _get_deck_manager(context)
	if deck_mgr == null:
		_append_log("检视跳过：无 deck_manager")
		return

	# 取出顶部 N 张
	var top_cards: Array = []
	for i in range(mini(scry_amount, deck_mgr.draw_pile.size())):
		top_cards.append(deck_mgr.draw_pile.pop_front())

	if top_cards.is_empty():
		_append_log("检视跳过：牌堆为空")
		return

	# 用 ChoiceService 展示卡牌选项
	var options: Array = []
	for i in range(top_cards.size()):
		var card = top_cards[i]
		var label_text: String = card.get_short_text() if card.has_method("get_short_text") else str(card.id)
		# 附带卡牌类型信息
		var type_text := ""
		if card is CardInstance:
			if card.corrupted:
				type_text = " (腐蚀)"
		if card.card_type == CardData.CardType.BIG_JOKER:
			type_text = " (大王)"
		elif card.card_type == CardData.CardType.SMALL_JOKER:
			type_text = " (小王)"
		elif card.card_type != CardData.CardType.NORMAL:
			type_text = " (特殊)"

		options.append({
			"id": str(i),
			"label": label_text + type_text,
			"desc": card.description if card.description else "",
			"enabled": true,
			"payload": card,
		})

	var request := {
		"title": "检视牌堆顶 %d 张" % top_cards.size(),
		"prompt": "选择 %d 张收入手牌（其余放回牌堆顶）" % draw_amount if draw_amount > 0 else "查看后全部放回牌堆顶",
		"mode": "multi",
		"min": draw_amount,
		"max": draw_amount,
		"cancelable": false,
		"options": options,
	}

	_append_log("检视：展示 %d 张牌堆顶卡牌" % top_cards.size())

	var result: Dictionary = await ChoiceService.request_choice(request)

	if result.get("cancelled", false):
		# 取消（不应发生）：全部放回
		for i in range(top_cards.size() - 1, -1, -1):
			deck_mgr.draw_pile.push_front(top_cards[i])
		return

	# 选中的收入手牌，未选的放回牌堆顶
	var picked_indices: Dictionary = {}
	for id_str in result.get("ids", []):
		picked_indices[int(id_str)] = true

	var hand_mgr: Node = context.get("hand_manager")
	if hand_mgr == null:
		# 无手牌管理器，全部放回
		for i in range(top_cards.size() - 1, -1, -1):
			deck_mgr.draw_pile.push_front(top_cards[i])
		return

	# 先放回未选中的（保持顺序：从后往前 push_front）
	for i in range(top_cards.size() - 1, -1, -1):
		if not picked_indices.has(i):
			deck_mgr.draw_pile.push_front(top_cards[i])

	# 选中的入手牌
	for i in range(top_cards.size()):
		if picked_indices.has(i):
			hand_mgr.add_card(top_cards[i])

	_append_log("检视完成：收入 %d 张，放回 %d 张" % [picked_indices.size(), top_cards.size() - picked_indices.size()])
