class_name DestroySelectedEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 销毁指定卡牌效果 (Demo 0.7)
# 职责：从弃牌堆中永久销毁 context.cards 指定的牌到销毁区
# 与 DestroyFromDiscardEffect 区别：本effect销毁玩家选中的特定牌
# 依赖：context.deck_manager + context.cards
# =========================================================


func execute(context: Dictionary) -> void:
	var cards: Array = context.get("cards", [])
	var deck_manager = context.get("deck_manager")

	if cards.is_empty():
		return
	if deck_manager == null:
		_append_log("销毁选中牌跳过：缺少 deck_manager")
		return

	var count := 0
	for card in cards:
		if card == null:
			continue
		var idx: int = deck_manager.discard_pile.find(card)
		if idx >= 0:
			deck_manager.discard_pile.remove_at(idx)
			deck_manager.destroyed_pile.append(card)
			count += 1

	if count > 0:
		deck_manager._update_deck_count()
	_append_log("销毁选中弃牌: %d 张" % count)