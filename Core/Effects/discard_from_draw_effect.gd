class_name DiscardFromDrawEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 就绪堆弃牌效果 (Demo 0.7)
# 职责：从就绪牌堆顶部弃置 N 张牌到弃牌堆
# params: {"amount": N}
# 依赖: context.deck_manager
# =========================================================


func execute(context: Dictionary) -> void:
	var amount: int = int(params.get("amount", 1))
	var deck_manager: Node = context.get("deck_manager") as Node

	if amount <= 0 or deck_manager == null:
		return

	var actual: int = mini(amount, deck_manager.draw_pile.size())
	if actual <= 0:
		_append_log("就绪堆弃牌跳过：就绪堆为空")
		return

	for _i in range(actual):
		var card = deck_manager.draw_pile.pop_front()
		# 统一走 discard_card：会触发 card_discarded、数量广播与变牌过期
		deck_manager.discard_card(card, "discard_from_draw")

	_append_log("就绪堆弃牌: %d/%d 张" % [actual, amount])