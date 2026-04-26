class_name HealEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 治疗效果（牌堆即生命）
# 职责：将弃牌堆底部 amount 张牌移回就绪牌堆底部
# 依赖：context.deck_manager
# =========================================================


func execute(_targets: Array, context: Dictionary = {}) -> void:
	var deck_manager = _get_deck_manager(context)
	if deck_manager == null:
		_append_log("治疗效果跳过：缺少 deck_manager 上下文")
		return

	var moved = 0
	while moved < amount and not deck_manager.discard_pile.is_empty():
		var card = deck_manager.discard_pile.pop_front()
		deck_manager.draw_pile.append(card)
		moved += 1

	if deck_manager.has_method("_update_deck_count"):
		deck_manager._update_deck_count()

	_append_log("治疗效果：moved=%d, requested=%d" % [moved, amount])
