class_name DiscardCardsEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 弃置指定卡牌效果 (Demo 0.7)
# 职责：从手牌中移除 context.cards 指定的牌并置入弃牌堆
# 与 DiscardEffect 区别：DiscardEffect 自动弃前N张，本effect弃玩家选中的牌
# 依赖：context.hand_manager + context.deck_manager + context.cards
# 通用：受伤选"弃手牌" / 弃牌阶段 共用
# =========================================================


func execute(context: Dictionary) -> void:
	var cards: Array = context.get("cards", [])
	var source: String = str(context.get("source", "discard"))
	var hand_manager = context.get("hand_manager")
	var deck_manager = context.get("deck_manager")

	if cards.is_empty():
		return
	if hand_manager == null or deck_manager == null:
		_append_log("弃置指定牌跳过：缺少 hand_manager 或 deck_manager")
		return

	var count := 0
	for card in cards:
		if card == null:
			continue
		if card in hand_manager.get_cards():
			hand_manager.remove_card(card)
			deck_manager.discard_card(card, source)
			count += 1

	_append_log("弃置选中手牌: %d 张 (source=%s)" % [count, source])