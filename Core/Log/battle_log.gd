class_name BattleLog
extends Node

# =========================================================
# 结构化战斗记录（回合内可回溯）
# 职责：
#   - 订阅 Events 信号，把战斗动作记成结构化条目 {turn, id, category, params}
#   - 提供"本回合"查询：count / sum / where（供技能条件与后续统计使用）
# 约定：
#   - 只记录，不渲染文案（文案由展示层以后统一生成，避免数值与文本漂移）
#   - 条目上限 MAX_ENTRIES，超出丢弃最老的
#   - 由 BattleController 创建，并在 start_battle() 调用 begin_battle()
#   - 不在战斗内时 _active=false，所有写入被忽略
# =========================================================

signal recorded(entry: Dictionary)

const MAX_ENTRIES := 2000

## 玩家节点名（用于区分"受到伤害"与"造成伤害"）
var player_name: String = ""

var _entries: Array[Dictionary] = []
var _turn: int = 0
var _active: bool = false


func _ready() -> void:
	Events.damage_dealt.connect(_on_damage_dealt)
	Events.heal_applied.connect(_on_heal_applied)
	Events.block_added.connect(_on_block_added)
	Events.card_played.connect(_on_card_played)
	Events.card_discarded.connect(_on_card_discarded)
	Events.cards_drawn.connect(_on_cards_drawn)
	Events.turn_started.connect(_on_turn_started)
	Events.turn_ended.connect(_on_turn_ended)


# =========================================================
# 生命周期
# =========================================================

## 战斗开始时调用：清空记录并接管信号
func begin_battle() -> void:
	_entries.clear()
	_turn = 0
	_active = true
	player_name = ""

	var bc := get_parent()
	if bc == null:
		return
	var pc = bc.get("player_controller")
	if pc is Node:
		player_name = str((pc as Node).name)
	var tm = bc.get("turn_manager")
	if tm != null:
		_turn = int(tm.get("turn_number"))


func end_battle() -> void:
	_active = false


func begin_turn(turn: int) -> void:
	_turn = maxi(turn, 0)


func current_turn() -> int:
	return _turn


func is_active() -> bool:
	return _active


# =========================================================
# 写入
# =========================================================

func emit_event(id: String, params: Dictionary = {}, category: String = "GENERAL") -> void:
	if not _active or id.is_empty():
		return
	var entry := {
		"turn": _turn,
		"id": id,
		"category": category,
		"params": params.duplicate(true),
	}
	_entries.append(entry)
	if _entries.size() > MAX_ENTRIES:
		_entries = _entries.slice(_entries.size() - MAX_ENTRIES)
	recorded.emit(entry)


# =========================================================
# 查询（本回合）
# =========================================================

func entries_this_turn(id: String = "") -> Array:
	var out: Array = []
	for e in _entries:
		if int(e["turn"]) != _turn:
			continue
		if not id.is_empty() and str(e["id"]) != id:
			continue
		out.append(e)
	return out


func count_this_turn(id: String) -> int:
	return entries_this_turn(id).size()


func has_this_turn(id: String) -> bool:
	return count_this_turn(id) > 0


func sum_this_turn(id: String, key: String) -> int:
	var total := 0
	for e in entries_this_turn(id):
		total += int(e["params"].get(key, 0))
	return total


func count_this_turn_where(id: String, key: String, value) -> int:
	var n := 0
	for e in entries_this_turn(id):
		if e["params"].get(key) == value:
			n += 1
	return n


func sum_this_turn_where(id: String, key: String, value, sum_key: String) -> int:
	var total := 0
	for e in entries_this_turn(id):
		if e["params"].get(key) == value:
			total += int(e["params"].get(sum_key, 0))
	return total


## 最近一条本回合记录（没有则空字典）
func last_this_turn(id: String) -> Dictionary:
	var list := entries_this_turn(id)
	return list[list.size() - 1] if not list.is_empty() else {}


## 任意回合的条目（turn 精确匹配）
func entries_for_turn(turn: int, id: String = "") -> Array:
	var out: Array = []
	for e in _entries:
		if int(e["turn"]) != turn:
			continue
		if not id.is_empty() and str(e["id"]) != id:
			continue
		out.append(e)
	return out


func count_turn_where(turn: int, id: String, key: String, value) -> int:
	var n := 0
	for e in entries_for_turn(turn, id):
		if e["params"].get(key) == value:
			n += 1
	return n


func sum_turn_where(turn: int, id: String, key: String, value, sum_key: String) -> int:
	var total := 0
	for e in entries_for_turn(turn, id):
		if e["params"].get(key) == value:
			total += int(e["params"].get(sum_key, 0))
	return total


## 最近一条某类记录（跨回合）
func last_entry(id: String) -> Dictionary:
	for i in range(_entries.size() - 1, -1, -1):
		if str(_entries[i]["id"]) == id:
			return _entries[i]
	return {}


## 最近一次"回合结束"记录（当前回合内调用 = 上回合末）
func last_turn_end() -> Dictionary:
	return last_entry("turn_ended")


# =========================================================
# 信号 → 记录
# =========================================================

func _on_damage_dealt(source: String, target: String, amount: int, final_amount: int, damage_type: String) -> void:
	emit_event("damage_dealt", {
		"source": source,
		"target": target,
		"amount": amount,
		"final_amount": final_amount,
		"damage_type": damage_type,
	}, "DAMAGE")


func _on_heal_applied(amount: int, actual: int) -> void:
	emit_event("heal", {"amount": amount, "actual": actual}, "HEAL")


func _on_block_added(target: String, amount: int) -> void:
	emit_event("block_added", {"target": target, "amount": amount}, "BLOCK")


func _on_card_played(card) -> void:
	emit_event("card_played", _card_params(card), "HAND")


func _on_card_discarded(card, reason: String) -> void:
	var p := _card_params(card)
	p["reason"] = reason
	emit_event("card_discarded", p, "HAND")


func _on_cards_drawn(count: int) -> void:
	emit_event("cards_drawn", {"count": count}, "HAND")


## 记录一次技能结算（含技能资源与原始目标，供"回响"复现）
func record_skill(skill, pattern_type: int, skill_name: String, total_damage: int, cards: Array, targets: Array) -> void:
	emit_event("skill_used", {
		"skill": skill,
		"skill_name": skill_name,
		"pattern_type": pattern_type,
		"total_damage": total_damage,
		"card_count": cards.size(),
		"cards": cards.duplicate(),
		"targets": targets.duplicate(),
	}, "SKILL")


func _on_turn_started(side) -> void:
	var bc := get_parent()
	if bc != null:
		var tm = bc.get("turn_manager")
		if tm != null:
			_turn = int(tm.get("turn_number"))
	emit_event("turn_started", {"side": int(side), "turn": _turn}, "TURN")


func _on_turn_ended(side) -> void:
	var p := {"side": int(side), "turn": _turn}
	var bc := get_parent()
	if bc != null:
		var pc = bc.get("player_controller")
		if pc != null:
			var dm = pc.get("deck_manager")
			if dm != null:
				var dp = dm.get("draw_pile")
				if dp is Array:
					p["draw_pile_size"] = dp.size()
				var dcp = dm.get("discard_pile")
				if dcp is Array:
					p["discard_pile_size"] = dcp.size()
			var hm = pc.get("hand_manager")
			if hm != null and hm.has_method("get_card_count"):
				p["hand_size"] = int(hm.get_card_count())
	emit_event("turn_ended", p, "TURN")


func _card_params(card) -> Dictionary:
	var out := {"card_id": "", "suit": -1, "rank": 0}
	if card == null:
		return out
	out["card_id"] = str(card.get("id"))
	out["suit"] = int(card.get("suit"))
	out["rank"] = int(card.get("rank"))
	return out
