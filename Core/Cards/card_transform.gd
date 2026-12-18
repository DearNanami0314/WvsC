class_name CardTransform
extends RefCounted

# =========================================================
# 卡牌变化记录 (Demo 1.7.2 变牌系统)
# 职责：描述“对一张 CardInstance 做了什么改变 + 持续到什么时候”
#   - SET_RANK      ：改点数（越界循环）
#   - SET_SUIT      ：改花色
#   - RANK_DELTA    ：点数加减（越界循环）
#   - BECOME_CARD   ：整张变成另一张牌（替换能力/类型/名字）
#
# 设计：CardInstance 保存“原始模板 + 变化列表”，每次重算时按顺序套用。
# =========================================================

enum Kind {
	SET_RANK,
	SET_SUIT,
	RANK_DELTA,
	BECOME_CARD,
}

enum Duration {
	UNTIL_DISCARD,   # 直到该牌再次进入弃牌堆（战斗结束也会清）
	END_OF_BATTLE,   # 战斗结束
	UNTIL_REST,      # 抵达高塔/节制休息区
	PERMANENT,       # 永久（随存档保存）
	UNTIL_TURN_END,  # 玩家回合结束（卡牌状态：污染等临时状态）
}

const CARD_REGISTRY := preload("res://Generated/card_registry.gd")

var kind: int = Kind.SET_RANK
var duration: int = Duration.UNTIL_DISCARD
## SET_RANK: rank；SET_SUIT: suit；RANK_DELTA: delta
var value: Variant = null
## BECOME_CARD: 目标卡 id
var card_id: String = ""
## BECOME_CARD: 目标模板（运行时解析）
var target_card: CardData = null
## 日志/调试用：哪个效果施加的
var source: String = ""


# =========================================================
# 构造
# =========================================================

static func make_set_rank(rank: int, dur: int, src: String = "") -> CardTransform:
	var t := CardTransform.new()
	t.kind = Kind.SET_RANK
	t.value = rank
	t.duration = dur
	t.source = src
	return t


static func make_set_suit(suit: int, dur: int, src: String = "") -> CardTransform:
	var t := CardTransform.new()
	t.kind = Kind.SET_SUIT
	t.value = suit
	t.duration = dur
	t.source = src
	return t


static func make_rank_delta(delta: int, dur: int, src: String = "") -> CardTransform:
	var t := CardTransform.new()
	t.kind = Kind.RANK_DELTA
	t.value = delta
	t.duration = dur
	t.source = src
	return t


static func make_become(cid: String, dur: int, src: String = "") -> CardTransform:
	var t := CardTransform.new()
	t.kind = Kind.BECOME_CARD
	t.card_id = cid
	t.duration = dur
	t.source = src
	var c = CARD_REGISTRY.get_entry(cid)
	if c is CardData:
		t.target_card = c
	return t


# =========================================================
# 序列化
# =========================================================

func to_dict() -> Dictionary:
	return {
		"kind": kind_to_string(kind),
		"duration": duration_to_string(duration),
		"value": value,
		"card_id": card_id,
		"source": source,
	}


static func from_dict(data: Dictionary) -> CardTransform:
	if not (data is Dictionary):
		return null
	var t := CardTransform.new()
	t.kind = kind_from_string(str(data.get("kind", "")))
	t.duration = duration_from_string(str(data.get("duration", "")))
	t.value = data.get("value", null)
	t.card_id = str(data.get("card_id", ""))
	t.source = str(data.get("source", ""))
	if t.kind == Kind.BECOME_CARD and not t.card_id.is_empty():
		var c = CARD_REGISTRY.get_entry(t.card_id)
		if c is CardData:
			t.target_card = c
	return t


static func kind_to_string(k: int) -> String:
	match k:
		Kind.SET_RANK: return "set_rank"
		Kind.SET_SUIT: return "set_suit"
		Kind.RANK_DELTA: return "rank_delta"
		Kind.BECOME_CARD: return "become_card"
		_: return "unknown"


static func kind_from_string(s: String) -> int:
	match s.strip_edges().to_lower():
		"set_rank": return Kind.SET_RANK
		"set_suit": return Kind.SET_SUIT
		"rank_delta": return Kind.RANK_DELTA
		"become_card", "become": return Kind.BECOME_CARD
		_: return Kind.SET_RANK


static func duration_to_string(d: int) -> String:
	match d:
		Duration.UNTIL_DISCARD: return "until_discard"
		Duration.END_OF_BATTLE: return "end_of_battle"
		Duration.UNTIL_REST: return "until_rest"
		Duration.PERMANENT: return "permanent"
		Duration.UNTIL_TURN_END: return "until_turn_end"
		_: return "until_discard"


static func duration_from_string(s: String) -> int:
	match s.strip_edges().to_lower():
		"until_discard", "discard": return Duration.UNTIL_DISCARD
		"end_of_battle", "battle", "until_battle": return Duration.END_OF_BATTLE
		"until_rest", "rest": return Duration.UNTIL_REST
		"permanent": return Duration.PERMANENT
		"until_turn_end", "turn_end": return Duration.UNTIL_TURN_END
		_: return Duration.UNTIL_DISCARD
