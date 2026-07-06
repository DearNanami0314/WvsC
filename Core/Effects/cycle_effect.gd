class_name CycleEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 轮转效果 (Demo 0.95)
# 职责：摸 X 张牌，然后选择弃 Y 张手牌
# 来源：效果.md 三.3
# =========================================================


func execute(context: Dictionary) -> void:
	var draw_n: int = int(params.get("draw", 2))
	var discard_n: int = int(params.get("discard", 1))

	var hand_mgr: Node = context.get("hand_manager")
	var deck_mgr: Node = _get_deck_manager(context)
	if hand_mgr == null or deck_mgr == null:
		_append_log("轮转跳过：缺少 hand_manager 或 deck_manager")
		return

	# 1. 抽牌
	for i in range(draw_n):
		var card = deck_mgr.draw_card()
		if card == null:
			break
		hand_mgr.add_card(card)
	_append_log("轮转：抽 %d 张" % draw_n)

	# 2. 选择弃牌（通过 ChoiceService）
	if discard_n <= 0:
		return

	var hand_cards: Array = hand_mgr.get_cards()
	if hand_cards.is_empty():
		return

	discard_n = mini(discard_n, hand_cards.size())

	var options: Array = []
	for i in range(hand_cards.size()):
		var card = hand_cards[i]
		var label_text: String = card.get_short_text() if card.has_method("get_short_text") else str(card.id)
		var type_text := ""
		if card is CardInstance and card.corrupted:
			type_text = " (腐蚀)"
		options.append({
			"id": str(i),
			"label": label_text + type_text,
			"desc": card.description if card.description else "",
			"enabled": true,
			"payload": card,
		})

	var request := {
		"title": "轮转",
		"prompt": "选择 %d 张手牌弃置" % discard_n,
		"mode": "multi",
		"min": discard_n,
		"max": discard_n,
		"cancelable": false,
		"options": options,
	}

	var result: Dictionary = await ChoiceService.request_choice(request)

	if result.get("cancelled", false):
		_append_log("轮转：选择被取消，跳过弃牌")
		return

	# 弃选中的牌
	var picked_cards: Array = []
	for payload in result.get("payloads", []):
		if payload != null:
			picked_cards.append(payload)

	for card in picked_cards:
		hand_mgr.remove_card(card)
		deck_mgr.discard_card(card, "cycle")

	_append_log("轮转完成：抽 %d 弃 %d" % [draw_n, picked_cards.size()])
