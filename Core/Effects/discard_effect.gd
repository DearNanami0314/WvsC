class_name DiscardEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 弃牌效果 (Demo 0.9)
# 职责：从手牌中移除 amount 张牌并置入弃牌堆
# 依赖：context.hand_manager + context.deck_manager
# 约定：由 PlayerLifeComponent 创建并推入 EffectStack
# =========================================================


func execute(context: Dictionary) -> void:
	var amount: int = int(params.get("amount", 1))
	var source: String = str(params.get("source", "damage"))
	var hand_manager = context.get("hand_manager")
	var deck_manager = context.get("deck_manager")

	if amount <= 0:
		return
	if hand_manager == null or deck_manager == null:
		_append_log("弃牌跳过：缺少 hand_manager 或 deck_manager")
		return

	var cards_snapshot: Array = hand_manager.get_cards()
	var count := mini(amount, cards_snapshot.size())

	for i in range(count):
		hand_manager.remove_card(cards_snapshot[i])
		deck_manager.discard_card(cards_snapshot[i], source)

	_append_log("弃牌: %d/%d (source=%s)" % [count, amount, source])
