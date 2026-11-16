class_name BattleEnvironment
extends Node

# =========================================================
# 战斗天气 / 场地管理器 (Demo 1.7.3)
# 职责：
#   - 读写 RunState.environment_state（跨战斗持久）
#   - 完整战斗轮 / 塔罗翻牌 tick
#   - 数值修正查询
#   - 事件触发器执行
# =========================================================

const PHASE_SCRIPT := preload("res://Core/Turn/phase.gd")

var battle_controller: Node = null
var state: EnvironmentState = null

var _player_turn_seen: int = 0


func setup(controller: Node) -> void:
	battle_controller = controller
	if RunManager.run_state != null:
		state = RunManager.run_state.environment_state
	if state == null:
		state = EnvironmentState.new()


func _ready() -> void:
	Events.turn_started.connect(_on_turn_started)
	Events.card_played.connect(_on_card_played)
	Events.skill_resolved.connect(_on_skill_resolved)
	Events.damage_dealt.connect(_on_damage_dealt)
	Events.environment_event.connect(_on_environment_event)
	if state == null:
		setup(battle_controller)


# =========================================================
# 设置
# =========================================================

func set_weather(id: String, duration: int = -2, mode: String = "replace", source: String = "") -> bool:
	return set_environment(EnvironmentData.Kind.WEATHER, id, duration, mode, source)


func set_field(id: String, duration: int = -2, mode: String = "replace", source: String = "") -> bool:
	return set_environment(EnvironmentData.Kind.FIELD, id, duration, mode, source)


func set_environment(kind: int, id: String, duration: int = -2,
		mode: String = "replace", source: String = "") -> bool:
	if state == null:
		return false
	if RunManager.run_state != null:
		return RunManager.run_state.set_environment(kind, id, duration, mode, source)
	return state.set_environment(kind, id, duration, mode, source)


func get_damage_multiplier(damage_type: String) -> float:
	return state.get_damage_multiplier(damage_type) if state != null else 1.0


func get_bonus(key: String) -> int:
	return state.get_bonus(key) if state != null else 0


# =========================================================
# 战斗轮 tick
# =========================================================

func _on_turn_started(side) -> void:
	if side != PHASE_SCRIPT.Side.PLAYER:
		return
	if battle_controller != null and bool(battle_controller.get("is_battle_over")):
		return

	_player_turn_seen += 1
	if _player_turn_seen == 1:
		# 第一轮：只触发 round_start，不扣 duration
		await _fire("round_start", {})
		return

	await _fire("round_end", {})
	if state != null:
		if RunManager.run_state != null:
			RunManager.run_state.tick_environment("round")
		else:
			state.tick_all("round")
	await _fire("round_start", {})


# =========================================================
# 事件
# =========================================================

func _on_card_played(card) -> void:
	await _fire("card_played", {"card": card})


func _on_skill_resolved(pattern_type: int, skill_name: String, total_damage: int, cards: Array) -> void:
	await _fire("skill_used", {
		"pattern_type": pattern_type,
		"skill_name": skill_name,
		"total_damage": total_damage,
		"cards": cards,
	})


func _on_damage_dealt(source: String, target: String, amount: int, final_amount: int, damage_type: String) -> void:
	var extra := {
		"damage_source": source,
		"damage_target": target,
		"damage_amount": amount,
		"damage_final_amount": final_amount,
		"damage_type": damage_type,
	}
	await _fire("damage_dealt", extra)
	await _fire("damage_taken", extra)


func _on_environment_event(event_name: String, kind: int, id: String) -> void:
	await _fire(event_name, {
		"environment_kind": kind,
		"environment_id": id,
	})


# =========================================================
# 触发执行
# =========================================================

func _fire(event_name: String, extra: Dictionary) -> void:
	if state == null or battle_controller == null:
		return
	var pc = battle_controller.get("player_controller")
	if pc == null:
		return
	var stack = pc.get_effect_stack() if pc.has_method("get_effect_stack") else null
	if stack == null:
		return

	var event_id := _event_id(event_name)
	if event_id < 0:
		return

	var ctx_base := {
		"battle_controller": battle_controller,
		"player_controller": pc,
		"deck_manager": pc.get("deck_manager"),
		"hand_manager": pc.get("hand_manager"),
		"character_stats": battle_controller.get("character_stats"),
		"effect_stack": stack,
		"source": "environment",
		"source_node": pc,
		"targets": [],
		"vars": {},
	}
	for k in extra.keys():
		ctx_base[k] = extra[k]

	var pushed := 0
	for kind in [EnvironmentData.Kind.WEATHER, EnvironmentData.Kind.FIELD]:
		var data := state.active_data(kind)
		if data == null:
			continue
		for trigger in data.triggers:
			if trigger == null or trigger.event != event_id:
				continue
			if not trigger.condition.strip_edges().is_empty():
				var ev := ConditionEvaluator.evaluate(trigger.condition, ctx_base)
				if not bool(ev.get("ok", false)) or not bool(ev.get("value", false)):
					continue
			for e in trigger.create_effects():
				stack.push(e, ctx_base.duplicate())
				pushed += 1

	if pushed == 0 or stack.is_resolving():
		return
	await stack.resolve_all()


func _event_id(name: String) -> int:
	match name:
		"round_start": return EnvironmentTrigger.Event.ROUND_START
		"round_end": return EnvironmentTrigger.Event.ROUND_END
		"card_played": return EnvironmentTrigger.Event.CARD_PLAYED
		"skill_used": return EnvironmentTrigger.Event.SKILL_USED
		"damage_dealt": return EnvironmentTrigger.Event.DAMAGE_DEALT
		"damage_taken": return EnvironmentTrigger.Event.DAMAGE_TAKEN
		"applied": return EnvironmentTrigger.Event.ENVIRONMENT_APPLIED
		"expired": return EnvironmentTrigger.Event.ENVIRONMENT_EXPIRED
		"reverted": return EnvironmentTrigger.Event.ENVIRONMENT_REVERTED
		_: return -1
