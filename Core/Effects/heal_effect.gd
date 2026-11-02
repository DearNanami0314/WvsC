class_name HealEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 治疗效果 — 牌堆即生命 (Demo 0.6 + Demo 0.95 ♥Q 增强)
# 职责：通过 BattleAPI.heal() 将弃牌堆底部的牌移回就绪牌堆
# 增强逻辑：牌库中有 ♥Q 时治疗量 +1
# =========================================================


func execute(context: Dictionary) -> void:
	var amount: int = _param_int(context, "amount", 0)
	# 腐蚀惩罚：效果减半
	var corruption_penalty: bool = bool(context.get("corruption_penalty", false))
	if corruption_penalty:
		amount = ceili(float(amount) * 0.5)
	# 全局加成（♥J 持有效果）
	var char_stats = context.get("character_stats")
	if char_stats and char_stats.bonus_heal > 0:
		amount += char_stats.bonus_heal
	# ♥Q 治疗增强：牌库中有 ♥Q 时 +1
	var deck_mgr: Node = context.get("deck_manager") as Node
	if deck_mgr:
		if _has_hearts_q(deck_mgr):
			amount += 1
			_append_log("♥Q 增强：治疗量 +1")
	BattleAPI.heal(amount, context)


func _has_hearts_q(deck_mgr: Node) -> bool:
	# 检查就绪牌堆
	for card in deck_mgr.draw_pile:
		if card is CardData and card.id == "hearts_q":
			return true
	# 检查弃牌堆
	for card in deck_mgr.discard_pile:
		if card is CardData and card.id == "hearts_q":
			return true
	return false
