class_name DestroyFromDiscardEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 弃牌堆销毁效果 (Demo 0.7)
# 职责：从弃牌堆中永久销毁 N 张牌到销毁区
# params: {"amount": N}
# 依赖: context.deck_manager
# =========================================================


func execute(context: Dictionary) -> void:
	var amount: int = int(params.get("amount", 1))
	var deck_manager: Node = context.get("deck_manager") as Node

	if amount <= 0 or deck_manager == null:
		return

	var actual: int = deck_manager.destroy_cards_from_discard(amount)
	_append_log("弃牌堆销毁: %d/%d 张" % [actual, amount])