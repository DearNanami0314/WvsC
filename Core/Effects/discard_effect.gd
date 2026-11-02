class_name DiscardEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 弃牌效果 (Demo 0.9)
# 职责：从手牌中移除 amount 张牌并置入弃牌堆
# 依赖：context.hand_manager + context.deck_manager
# 约定：由 PlayerLifeComponent 创建并推入 EffectStack
# =========================================================


func execute(context: Dictionary) -> void:
	var amount: int = _param_int(context, "amount", 1)
	var source: String = str(params.get("source", "damage"))
	var random: bool = bool(params.get("random", false))
	var hand_manager = _get_hand_manager(context)
	var deck_manager = _get_deck_manager(context)

	if amount <= 0:
		return
	if hand_manager == null or deck_manager == null:
		_append_log("弃牌效果跳过：缺少 hand_manager 或 deck_manager")
		return

	var cards_snapshot: Array = hand_manager.get_cards()
	if random:
		cards_snapshot.shuffle()
	var count := mini(amount, cards_snapshot.size())

	for i in range(count):
		hand_manager.remove_card(cards_snapshot[i])
		deck_manager.discard_card(cards_snapshot[i], source)

	_append_log("弃牌: %d/%d (source=%s, random=%s)" % [count, amount, source, str(random)])
