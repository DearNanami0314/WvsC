class_name PatternEngine
extends RefCounted

# =========================================================
# 牌型识别引擎（Demo 0.3 Phase 1）
# 支持：单张 / 对子 / 三条 / 顺子 / 同花 / 葫芦 / 四条
# =========================================================


func detect(cards: Array) -> PatternTypes.Type:
	var all := detect_all(cards)
	return all[0] if not all.is_empty() else PatternTypes.Type.INVALID


## 返回这组牌满足的所有牌型（按优先级降序）
## 5 张时可能同时满足多个（同花顺 = 同花 + 顺子）；其余情况至多一个
func detect_all(cards: Array) -> Array[int]:
	var result: Array[int] = []
	if cards.is_empty():
		return result

	# 带 play_blocked 的牌在牌型辨识时视为不存在
	var usable: Array = []
	for c in cards:
		if c is CardInstance and c.is_play_blocked():
			continue
		usable.append(c)
	cards = usable
	if cards.is_empty():
		return result

	match cards.size():
		1:
			result.append(PatternTypes.Type.SINGLE)
		2:
			if _is_same_rank(cards):
				result.append(PatternTypes.Type.PAIR)
		3:
			if _is_same_rank(cards):
				result.append(PatternTypes.Type.THREE_OF_A_KIND)
		4:
			if _is_four_of_a_kind(cards):
				result.append(PatternTypes.Type.FOUR_OF_A_KIND)
		5:
			# 葫芦 > 同花 > 顺子（葫芦与同花不会共存：同花必然点数全不同）
			if _is_full_house(cards):
				result.append(PatternTypes.Type.FULL_HOUSE)
			if _is_flush(cards):
				result.append(PatternTypes.Type.FLUSH)
			if _is_straight(cards):
				result.append(PatternTypes.Type.STRAIGHT)
		_:
			pass
	return result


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
