class_name BattleInfoQuery
extends RefCounted

# =========================================================
# 回合内维度查询（供条件表达式使用，只读）
# 用法（在 condition 字符串里）：
#   q.played_suit("spade") >= 3
#   q.played_rank(13) >= 1
#   q.played_card("jokers_big") >= 1
#   q.discarded_suit("heart") >= 2
#   q.damage_dealt_of_type("poison") >= 4
#   q.damage_taken_of_type("slash") == 0
#   q.damage_dealt_by("PlayerController") >= 10
#   q.skill_used("PAIR") >= 2
#   q.skill_named("元素调和") >= 1
# 约定：
#   - 只统计"当前回合"（BattleLog.entries_this_turn）
#   - 弃牌的维度统计自动排除 reason == "played"（打出不是弃牌）
#   - 数据缺失/未知参数一律返回 0，绝不报错
# =========================================================

## 表达式里允许调用的方法（导入期校验用）
const PUBLIC_METHODS: Array[String] = [
	"played_suit", "played_rank", "played_card",
	"discarded_suit", "discarded_card", "discarded_reason",
	"damage_dealt_of_type", "damage_taken_of_type",
	"damage_dealt_by", "damage_taken_from",
	"skill_used", "skill_named",
	"damage_taken_from_previous_turn",
	"weather_is", "field_is",
	"enemy_count_by_id",
	"symbiont_hp",
]

const SUITS: Array[String] = ["spade", "heart", "club", "diamond"]
const DAMAGE_TYPES: Array[String] = [
	"slash", "pierce", "blunt",
	"burn", "freeze", "poison", "force", "psychic", "radiant", "necrotic",
]

var _log: BattleLog = null
var _player_name: String = ""
var _target_name: String = ""
var _context: Dictionary = {}


func _init(log: BattleLog = null, target_name: String = "", context: Dictionary = {}) -> void:
	_log = log
	_target_name = target_name
	_context = context
	if log != null:
		_player_name = log.player_name


# =========================================================
# 出牌维度
# =========================================================

func played_suit(suit_name: String) -> int:
	var sid := suit_id(suit_name)
	if _log == null or sid < 0:
		return 0
	return _log.count_this_turn_where("card_played", "suit", sid)


func played_rank(rank: int) -> int:
	if _log == null:
		return 0
	return _log.count_this_turn_where("card_played", "rank", rank)


func played_card(card_id: String) -> int:
	if _log == null:
		return 0
	return _log.count_this_turn_where("card_played", "card_id", card_id)


# =========================================================
# 弃牌维度（排除"打出"）
# =========================================================

func discarded_suit(suit_name: String) -> int:
	var sid := suit_id(suit_name)
	if sid < 0:
		return 0
	return _count_discarded("suit", sid)


func discarded_card(card_id: String) -> int:
	return _count_discarded("card_id", card_id)


func discarded_reason(reason: String) -> int:
	return _count_discarded("reason", reason, false)


# =========================================================
# 伤害维度
# =========================================================

func damage_dealt_of_type(damage_type: String) -> int:
	return _damage_sum("", "", damage_type)


func damage_taken_of_type(damage_type: String) -> int:
	return _damage_sum(_player_name, "", damage_type)


func damage_dealt_by(source_name: String) -> int:
	return _damage_sum("", source_name, "")


func damage_taken_from(source_name: String) -> int:
	return _damage_sum(_player_name, source_name, "")


## 上回合来自当前目标的伤害
func damage_taken_from_previous_turn() -> int:
	if _log == null:
		return 0
	var prev := _log.current_turn() - 1
	if prev < 0:
		return 0
	var total := 0
	for e in _log.entries_for_turn(prev, "damage_dealt"):
		var p: Dictionary = e["params"]
		if str(p.get("target", "")) != _player_name:
			continue
		if not _target_name.is_empty() and str(p.get("source", "")) != _target_name:
			continue
		total += int(p.get("final_amount", 0))
	return total


func skill_used(pattern_name: String) -> int:
	if _log == null:
		return 0
	var key := pattern_name.strip_edges().to_upper()
	if not PatternTypes.Type.has(key):
		return 0
	return _log.count_this_turn_where("skill_used", "pattern_type", int(PatternTypes.Type[key]))


func skill_named(skill_name: String) -> int:
	if _log == null:
		return 0
	return _log.count_this_turn_where("skill_used", "skill_name", skill_name)


# =========================================================
# 静态校验（导入期）
# =========================================================

static func suit_id(name: String) -> int:
	match name.strip_edges().to_lower():
		"spade", "s", "♠":
			return CardData.Suit.SPADE
		"heart", "h", "♥":
			return CardData.Suit.HEART
		"club", "c", "♣":
			return CardData.Suit.CLUB
		"diamond", "d", "♦":
			return CardData.Suit.DIAMOND
		_:
			return -1


## 返回 "" 表示合法，否则为错误文案
static func validate_call(method: String, arg: String) -> String:
	if not PUBLIC_METHODS.has(method):
		return "未知的查询方法 '%s'；可选: %s" % [method, ", ".join(PUBLIC_METHODS)]
	match method:
		"played_suit", "discarded_suit":
			if suit_id(arg) < 0:
				return "未知花色 '%s'（可选: spade/heart/club/diamond）" % arg
		"damage_dealt_of_type", "damage_taken_of_type":
			if not DAMAGE_TYPES.has(_norm_type(arg)):
				return "未知伤害类型 '%s'（可选: %s）" % [arg, " / ".join(DAMAGE_TYPES)]
	return ""


# =========================================================
# 天气 / 场地
# =========================================================

func weather_is(id: String) -> bool:
	var env = BattleQuery.environment_state(_context)
	if env == null:
		return id == "serenity"
	return str(env.active_id(EnvironmentData.Kind.WEATHER)) == id


func field_is(id: String) -> bool:
	var env = BattleQuery.environment_state(_context)
	if env == null:
		return id == "void"
	return str(env.active_id(EnvironmentData.Kind.FIELD)) == id


func enemy_count_by_id(enemy_id: String) -> int:
	return BattleQuery.count_enemies_by_id(_context, enemy_id)


func symbiont_hp() -> int:
	return BattleQuery.symbiont_hp(_context)


# =========================================================
# 内部
# =========================================================

func _count_discarded(key: String, value, skip_played: bool = true) -> int:
	if _log == null:
		return 0
	var n := 0
	for e in _log.entries_this_turn("card_discarded"):
		var p: Dictionary = e["params"]
		if skip_played and str(p.get("reason", "")) == "played":
			continue
		if p.get(key) == value:
			n += 1
	return n


## target_name / source_name 为空表示不限；damage_type 为空表示不限类型
func _damage_sum(target_name: String, source_name: String, damage_type: String) -> int:
	if _log == null:
		return 0
	var want_type := _norm_type(damage_type)
	var filter_type := not damage_type.strip_edges().is_empty()
	var total := 0
	for e in _log.entries_this_turn("damage_dealt"):
		var p: Dictionary = e["params"]
		if not target_name.is_empty() and str(p.get("target", "")) != target_name:
			continue
		if not source_name.is_empty() and str(p.get("source", "")) != source_name:
			continue
		if filter_type and _norm_type(str(p.get("damage_type", ""))) != want_type:
			continue
		total += int(p.get("final_amount", 0))
	return total


static func _norm_type(t: String) -> String:
	return DamageTypes.normalize(t)
