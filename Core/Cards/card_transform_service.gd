class_name CardTransformService
extends RefCounted

# =========================================================
# 变牌服务 (Demo 1.7.2)
# 职责：统一入口，负责：
#   - 拒绝大小王的变化
#   - 施加 CardTransform
#   - 按持续时间过期
#   - 发出 Events.card_transformed（UI/持有型效果刷新）
# =========================================================

const CardTransformScript := preload("res://Core/Cards/card_transform.gd")


## 施加一条变化；成功返回 true
static func apply(card, t) -> bool:
	if card == null or t == null:
		return false
	if not (card is CardInstance):
		return false
	if card.is_joker():
		return false
	if t.kind == CardTransformScript.Kind.BECOME_CARD:
		if t.target_card == null:
			push_warning("[CardTransformService] BECOME 目标无效: %s" % t.card_id)
			return false
		if t.target_card.is_joker():
			return false

	card.apply_transform(t)
	Events.card_transformed.emit(card, t)
	return true


## 让一张牌的指定 duration 变化过期；返回是否有变化被移除
static func expire_card(card, duration: int, emit_signal: bool = true) -> bool:
	if card == null or not (card is CardInstance):
		return false
	if card.expire_duration(duration):
		if emit_signal:
			Events.card_transformed.emit(card, null)
		return true
	return false


## 批量过期；返回变化的牌数
static func expire_cards(cards: Array, duration: int, emit_signal: bool = false) -> int:
	var n := 0
	for card in cards:
		if expire_card(card, duration, emit_signal):
			n += 1
	return n
