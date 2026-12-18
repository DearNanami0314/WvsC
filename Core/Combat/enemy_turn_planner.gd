class_name EnemyTurnPlanner
extends RefCounted

# =========================================================
# 怪物出招规划器 (Demo 1.4 怪物牌型机制)
# 职责：给定手牌与技能表，按优先级把牌拆成若干牌型
#   - 技能按 priority 降序，逐个尝试凑牌型，第一个凑出的被采用
#   - 消耗对应牌后继续，直到无法再凑出任何技能
#   - 返回 [{ "skill": EnemySkill, "cards": Array }, ...]
# 纯逻辑，不接触场景树
# =========================================================

const PATTERN_TYPES := preload("res://Core/Pattern/pattern_types.gd")

## 规划一次出招
func plan(hand: Array, skills: Array) -> Array:
	var remaining: Array = hand.duplicate()
	var result: Array = []
	if remaining.is_empty() or skills.is_empty():
		return result

	# 按优先级降序
	var sorted: Array = []
	for s in skills:
		if s != null:
			sorted.append(s)
	sorted.sort_custom(func(a, b): return int(a.priority) > int(b.priority))

	var guard := 0
	while not remaining.is_empty() and guard < 64:
		guard += 1
		var matched := false
		for skill in sorted:
			var pattern: int = int(skill.pattern_type)
			var used: Array = try_form(pattern, remaining, skill)
			if not used.is_empty():
				result.append({"skill": skill, "cards": used})
				for c in used:
					remaining.erase(c)
				matched = true
				break
		if not matched:
			break
	return result


## 尝试从 cards 中凑出指定牌型，返回用到的牌（失败返回空数组）
func try_form(pattern: int, cards: Array, skill = null) -> Array:
	match pattern:
		PATTERN_TYPES.Type.SINGLE:
			return _take_single(cards, _allowed_suit_values(skill))
		PATTERN_TYPES.Type.PAIR:
			return _take_same_rank(cards, 2)
		PATTERN_TYPES.Type.THREE_OF_A_KIND:
			return _take_same_rank(cards, 3)
		PATTERN_TYPES.Type.FOUR_OF_A_KIND:
			return _take_same_rank(cards, 4)
		PATTERN_TYPES.Type.STRAIGHT:
			return _take_straight(cards)
		PATTERN_TYPES.Type.FLUSH:
			return _take_flush(cards)
		PATTERN_TYPES.Type.FULL_HOUSE:
			return _take_full_house(cards)
		_:
			return []


# =========================================================
# 各牌型实现
# =========================================================

## 单张：取手牌第一张；allowed_suits 非空时只取允许花色
func _take_single(cards: Array, allowed_suits: Array = []) -> Array:
	for c in cards:
		var cd := c as CardData
		if cd == null:
			continue
		if allowed_suits.is_empty() or allowed_suits.has(int(cd.suit)):
			return [c]
	return []


## 把 EnemySkill.allowed_suits 转成 CardData.Suit 枚举值
func _allowed_suit_values(skill) -> Array:
	var out: Array = []
	if skill == null:
		return out
	var raw = skill.get("allowed_suits")
	if raw == null:
		return out
	for name in raw:
		var key := str(name).strip_edges().to_upper()
		if CardData.Suit.has(key):
			out.append(int(CardData.Suit[key]))
	return out


## 同点数 n 张
func _take_same_rank(cards: Array, n: int) -> Array:
	var groups := _group_by_rank(cards)
	for r in groups.keys():
		var group: Array = groups[r]
		if group.size() >= n:
			return group.slice(0, n)
	return []


## 顺子：5 张连续点数（A 可作 1 或 14）
func _take_straight(cards: Array) -> Array:
	var by_rank := {}
	for c in cards:
		var cd := c as CardData
		if cd == null:
			continue
		if not by_rank.has(cd.rank):
			by_rank[cd.rank] = cd
	var ranks: Array = by_rank.keys()
	ranks.sort()
	# 常规连续
	var run: Array = []
	for r in ranks:
		if run.is_empty() or r == int(run[run.size() - 1]) + 1:
			run.append(r)
		else:
			run = [r]
		if run.size() >= 5:
			var five: Array = run.slice(run.size() - 5, run.size())
			return _cards_for_ranks(five, by_rank)
	# A 作高位：10-J-Q-K-A
	if by_rank.has(1):
		var need := [10, 11, 12, 13, 1]
		var ok := true
		for r in need:
			if not by_rank.has(r):
				ok = false
				break
		if ok:
			return _cards_for_ranks(need, by_rank)
	return []


## 同花：5 张同花色
func _take_flush(cards: Array) -> Array:
	var groups := _group_by_suit(cards)
	for s in groups.keys():
		var group: Array = groups[s]
		if group.size() >= 5:
			return group.slice(0, 5)
	return []


## 葫芦：3 张同点数 + 2 张另一点数
func _take_full_house(cards: Array) -> Array:
	var groups := _group_by_rank(cards)
	var three_rank := -1
	var pair_rank := -1
	# 选点数个数最多的作为三条
	for r in groups.keys():
		if (groups[r] as Array).size() >= 3:
			if three_rank < 0 or (groups[r] as Array).size() > (groups[three_rank] as Array).size():
				three_rank = r
	if three_rank < 0:
		return []
	for r in groups.keys():
		if r == three_rank:
			continue
		if (groups[r] as Array).size() >= 2:
			pair_rank = r
			break
	if pair_rank < 0:
		return []
	var result: Array = []
	result.append_array((groups[three_rank] as Array).slice(0, 3))
	result.append_array((groups[pair_rank] as Array).slice(0, 2))
	return result


# =========================================================
# 辅助
# =========================================================

func _group_by_rank(cards: Array) -> Dictionary:
	var groups := {}
	for c in cards:
		var cd := c as CardData
		if cd == null:
			continue
		if not groups.has(cd.rank):
			groups[cd.rank] = []
		groups[cd.rank].append(c)
	return groups


func _group_by_suit(cards: Array) -> Dictionary:
	var groups := {}
	for c in cards:
		var cd := c as CardData
		if cd == null:
			continue
		if not groups.has(cd.suit):
			groups[cd.suit] = []
		groups[cd.suit].append(c)
	return groups


func _cards_for_ranks(ranks: Array, by_rank: Dictionary) -> Array:
	var result: Array = []
	for r in ranks:
		if by_rank.has(r):
			result.append(by_rank[r])
	return result
