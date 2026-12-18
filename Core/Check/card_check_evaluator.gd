class_name CardCheckEvaluator
extends RefCounted

# =========================================================
# 抽卡判定评估器 (Demo 1.9-P5)
# 规则：
#   - 从 draw/discard/destroyed 三堆随机取样，不修改牌堆
#   - 支持点数/花色/颜色/奇偶；ANY/ALL/COUNT/SUM/HIGHEST/LOWEST
#   - 可吃 CharacterStats.modifiers（value_bonus_modifier / count_bonus_modifier）
# =========================================================


static func evaluate(node, stats, rng: RandomNumberGenerator = null) -> Dictionary:
	var cards := _sample_cards(int(node.draw_count), stats, rng)
	var drawn := cards.size()
	var value_bonus := _modifier(stats, str(node.value_bonus_modifier))
	var count_bonus := _modifier(stats, str(node.count_bonus_modifier))

	if drawn <= 0:
		return {
			"success": false,
			"cards": [],
			"drawn": 0,
			"matched": 0,
			"summary": "牌堆为空，判定失败。",
		}

	var aggregate := int(node.aggregate)
	var subject := int(node.subject)
	var is_numeric := subject == CardCheckNode.Subject.RANK or subject == CardCheckNode.Subject.PARITY

	if aggregate == CardCheckNode.Aggregate.SUM \
			or aggregate == CardCheckNode.Aggregate.HIGHEST \
			or aggregate == CardCheckNode.Aggregate.LOWEST:
		if not is_numeric:
			return _result(false, cards, 0, "花色/颜色判定只支持 ANY / ALL / COUNT。", 0)

		var values: Array[int] = []
		for card in cards:
			values.append(_subject_value(card, subject))
		var agg_value := 0
		match aggregate:
			CardCheckNode.Aggregate.SUM:
				for v in values:
					agg_value += v
			CardCheckNode.Aggregate.HIGHEST:
				agg_value = values[0]
				for v in values:
					agg_value = maxi(agg_value, v)
			CardCheckNode.Aggregate.LOWEST:
				agg_value = values[0]
				for v in values:
					agg_value = mini(agg_value, v)
		agg_value += value_bonus
		var ok := _compare(agg_value, int(node.comparator), int(node.target_value))
		var summary := "抽到：%s\n判定值：%d（要求 %s %d）\n结果：%s" % [
			_cards_text(cards),
			agg_value,
			_comparator_text(int(node.comparator)),
			int(node.target_value),
			"成功" if ok else "失败",
		]
		return _result(ok, cards, 0, summary, agg_value)

	# ANY / ALL / COUNT：逐张判定
	var matched := 0
	for card in cards:
		var v := _subject_value(card, subject)
		var matched_card := false
		match subject:
			CardCheckNode.Subject.SUIT:
				matched_card = _suit_key(card.suit) == str(node.target_suit).to_lower()
			CardCheckNode.Subject.COLOR:
				matched_card = _color_key(card.suit) == str(node.target_color).to_lower()
			_:
				if subject == CardCheckNode.Subject.RANK:
					v += value_bonus
				matched_card = _compare(v, int(node.comparator), int(node.target_value))
		if matched_card:
			matched += 1

	matched = clampi(matched + count_bonus, 0, drawn)
	var success := false
	var need := 1
	match aggregate:
		CardCheckNode.Aggregate.ANY:
			success = matched >= 1
			need = 1
		CardCheckNode.Aggregate.ALL:
			success = matched >= drawn
			need = drawn
		CardCheckNode.Aggregate.COUNT:
			need = maxi(int(node.required_count), 1)
			success = matched >= need
		_:
			success = false

	var summary := "抽到：%s\n满足：%d / %d（需要至少 %d）\n结果：%s" % [
		_cards_text(cards),
		matched,
		drawn,
		need,
		"成功" if success else "失败",
	]
	return _result(success, cards, matched, summary, 0)


# =========================================================
# 取样
# =========================================================

static func _sample_cards(count: int, stats, rng: RandomNumberGenerator = null) -> Array:
	var pool: Array = []
	if stats != null:
		pool.append_array(stats.draw_pile)
		pool.append_array(stats.discard_pile)
		pool.append_array(stats.destroyed_pile)
	var clean: Array = []
	for card in pool:
		if card != null:
			clean.append(card)
	if clean.is_empty():
		return []

	var generate := rng
	if generate == null:
		generate = RandomNumberGenerator.new()
		generate.randomize()

	var n := mini(maxi(count, 1), clean.size())
	var out: Array = []
	for i in range(n):
		var j := generate.randi_range(i, clean.size() - 1)
		var tmp = clean[i]
		clean[i] = clean[j]
		clean[j] = tmp
		out.append(clean[i])
	return out


# =========================================================
# 比较
# =========================================================

static func _subject_value(card, subject: int) -> int:
	match subject:
		CardCheckNode.Subject.RANK:
			return int(card.rank)
		CardCheckNode.Subject.PARITY:
			return int(card.rank) % 2
		CardCheckNode.Subject.SUIT:
			return int(card.suit)
		CardCheckNode.Subject.COLOR:
			return 0 if _color_key(card.suit) == "red" else 1
		_:
			return int(card.rank)


static func _compare(value: int, comparator: int, target: int) -> bool:
	match comparator:
		CardCheckNode.Comparator.GE:
			return value >= target
		CardCheckNode.Comparator.GT:
			return value > target
		CardCheckNode.Comparator.LE:
			return value <= target
		CardCheckNode.Comparator.LT:
			return value < target
		CardCheckNode.Comparator.EQ:
			return value == target
		_:
			return false


static func _suit_key(suit: int) -> String:
	match suit:
		0:
			return "spade"
		1:
			return "heart"
		2:
			return "club"
		3:
			return "diamond"
		_:
			return "?"


static func _color_key(suit: int) -> String:
	return "red" if int(suit) == 1 or int(suit) == 3 else "black"


static func _modifier(stats, key: String) -> int:
	if stats == null or key.strip_edges().is_empty():
		return 0
	if not stats.has_method("get_modifier"):
		return 0
	return int(round(stats.get_modifier(key)))


static func _cards_text(cards: Array) -> String:
	var parts: Array[String] = []
	for card in cards:
		if card.has_method("get_short_text"):
			parts.append(str(card.get_short_text()))
		else:
			parts.append(str(card.name))
	return "、".join(parts) if not parts.is_empty() else "（无）"


static func _result(success: bool, cards: Array, matched: int, summary: String, aggregate_value: int) -> Dictionary:
	return {
		"success": success,
		"cards": cards,
		"drawn": cards.size(),
		"matched": matched,
		"aggregate_value": aggregate_value,
		"summary": summary,
	}


static func _comparator_text(value: int) -> String:
	match value:
		CardCheckNode.Comparator.GE:
			return "≥"
		CardCheckNode.Comparator.GT:
			return ">"
		CardCheckNode.Comparator.LE:
			return "≤"
		CardCheckNode.Comparator.LT:
			return "<"
		CardCheckNode.Comparator.EQ:
			return "="
		_:
			return "?"
