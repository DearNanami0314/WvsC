class_name PatternEngine
extends RefCounted

# =========================================================
# 牌型识别引擎（Demo 0.3 Phase 1）
# 支持：单张 / 对子 / 三条 / 顺子 / 同花 / 葫芦 / 四条
# =========================================================


func detect(cards: Array) -> PatternTypes.Type:
	if cards.is_empty():
		return PatternTypes.Type.INVALID

	match cards.size():
		1:
			return PatternTypes.Type.SINGLE
		2:
			if _is_same_rank(cards):
				return PatternTypes.Type.PAIR
			return PatternTypes.Type.INVALID
		3:
			if _is_same_rank(cards):
				return PatternTypes.Type.THREE_OF_A_KIND
			return PatternTypes.Type.INVALID
		4:
			if _is_four_of_a_kind(cards):
				return PatternTypes.Type.FOUR_OF_A_KIND
			return PatternTypes.Type.INVALID
		5:
			return _detect_five_cards(cards)
		_:
			return PatternTypes.Type.INVALID


func _detect_five_cards(cards: Array) -> PatternTypes.Type:
	# 按优先级识别：葫芦 > 同花 > 顺子
	var is_fh := _is_full_house(cards)
	var is_fl := _is_flush(cards)
	var is_st := _is_straight(cards)
	var suits: Array = []
	for c in cards:
		var card := c as CardData
		if card:
			suits.append(card.suit)
	Log.d("[DBG-PatternEngine] 5张牌检测: full_house=%s flush=%s straight=%s suits=%s" % [is_fh, is_fl, is_st, str(suits)])
	if is_fh:
		return PatternTypes.Type.FULL_HOUSE

	if is_fl:
		return PatternTypes.Type.FLUSH

	if is_st:
		return PatternTypes.Type.STRAIGHT

	return PatternTypes.Type.INVALID


func _is_same_rank(cards: Array) -> bool:
	if cards.is_empty():
		return false

	var first_card := cards[0] as CardData
	if not first_card:
		return false

	for c in cards:
		var card := c as CardData
		if not card or card.rank != first_card.rank:
			return false

	return true


func _count_by_rank(cards: Array) -> Dictionary:
	var counts := {}

	for c in cards:
		var card := c as CardData
		if not card:
			return {}

		if not counts.has(card.rank):
			counts[card.rank] = 0
		counts[card.rank] += 1

	return counts


func _is_flush(cards: Array) -> bool:
	if cards.size() != 5:
		return false

	var first_card := cards[0] as CardData
	if not first_card:
		return false

	for c in cards:
		var card := c as CardData
		if not card or card.suit != first_card.suit:
			return false

	return true


func _is_straight(cards: Array) -> bool:
	if cards.size() != 5:
		return false

	var ranks: Array = []
	for c in cards:
		var card := c as CardData
		if not card:
			return false
		ranks.append(card.rank)

	ranks.sort()

	# 去重后不是 5 张，说明有重复点数，不可能是顺子
	for i in range(1, ranks.size()):
		if ranks[i] == ranks[i - 1]:
			return false

	# 常规顺子（含 A-2-3-4-5）
	if _is_consecutive(ranks):
		return true

	# A 作高位（10-J-Q-K-A）
	if ranks[0] == 1:
		var high_ranks: Array = []
		for r in ranks:
			high_ranks.append(14 if r == 1 else r)
		high_ranks.sort()
		if _is_consecutive(high_ranks):
			return true

	return false


func _is_consecutive(sorted_ranks: Array) -> bool:
	if sorted_ranks.size() < 2:
		return false

	for i in range(1, sorted_ranks.size()):
		if sorted_ranks[i] != sorted_ranks[i - 1] + 1:
			return false

	return true


func _is_full_house(cards: Array) -> bool:
	if cards.size() != 5:
		return false

	var counts := _count_by_rank(cards)
	if counts.size() != 2:
		return false

	var values := counts.values()
	values.sort()
	return values == [2, 3]


func _is_four_of_a_kind(cards: Array) -> bool:
	if cards.size() != 4:
		return false

	var counts := _count_by_rank(cards)
	if counts.size() != 1:
		return false

	return counts.values().has(4)
