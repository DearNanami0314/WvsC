class_name EnemyController
extends Node

# =========================================================
# 敌方战斗控制器 (Demo 0.95)
# 职责：
#   - 从 EnemyData 读取属性，AI 决策，执行动作
#   - 管理时间条（10→0 倒计时，到 0 触发技能）
#   - 多敌人实例各自独立运行
# =========================================================

@export var action_delay_seconds: float = 0.3

var _is_acting := false
var _enemy_turn_index := 0
var _enemy_index: int = 0
var _ai: EnemyAIBase
var _data: EnemyData

# 时间条
var time_bar_active: bool = false
var time_bar_position: int = -1
var time_bar_start: int = -1
var time_bar_tick: int = 1
var time_bar_skill_id: String = ""

# 二阶段
var _phase_two_activated := false


func setup(data: EnemyData, enemy_index: int) -> void:
	if data == null:
		push_error("[EnemyController] setup: enemy_data 为空")
		return
	_data = data
	_enemy_index = enemy_index

	# 通知 UI 当前索引
	var enemy_ui = get_parent().get_node_or_null("EnemyUI") as EnemyUI
	if enemy_ui:
		enemy_ui.set_enemy_index(enemy_index)

	_ai = SimpleWeightAI.new()
	_ai.attack_weight = data.ai_attack_weight
	_ai.defend_weight = data.ai_defend_weight
	Log.d("[EnemyController] AI初始化: %s (index=%d), attack=%d, defend=%d" % [data.enemy_name, enemy_index, data.ai_attack_weight, data.ai_defend_weight])

	# 时间条初始化
	time_bar_start = data.time_bar_start
	time_bar_active = data.time_bar_start >= 0
	if time_bar_active:
		time_bar_position = data.time_bar_start
		time_bar_tick = data.time_bar_tick
		time_bar_skill_id = data.time_bar_skill_id
		Log.d("[EnemyController] 时间条初始化: start=%d, tick=%d, skill=%s" % [time_bar_start, time_bar_tick, time_bar_skill_id])
		Events.enemy_time_bar_changed.emit(_enemy_index, time_bar_position)

	# 监听 HP 变化（二阶段触发）
	var life_comp = get_parent().get_node_or_null("LifeComponent")
	if life_comp and life_comp.has_signal("hp_changed"):
		life_comp.hp_changed.connect(_on_hp_changed)

	Events.turn_started.connect(_on_turn_started)
	call_deferred("_broadcast_initial_intent")


func is_acting() -> bool:
	return _is_acting


# =========================================================
# 时间条
# =========================================================

## 推进时间条（每回合末自动 -tick）
## 返回是否已触发（position ≤ 0）
func advance_time_bar() -> bool:
	if not time_bar_active:
		return false

	time_bar_position -= time_bar_tick
	Events.enemy_time_bar_changed.emit(_enemy_index, time_bar_position)

	if time_bar_position <= 0:
		# 触发 → 重置 + 广播
		time_bar_position = time_bar_start
		Events.enemy_time_bar_changed.emit(_enemy_index, time_bar_position)
		Events.enemy_time_bar_triggered.emit(_enemy_index, time_bar_skill_id)
		Log.d("[EnemyController] 时间条触发! index=%d, skill=%s" % [_enemy_index, time_bar_skill_id])
		return true

	return false


## 外部效果调整时间条（正数=推进，负数=回退）
func adjust_time_bar(amount: int) -> void:
	if not time_bar_active:
		return
	time_bar_position = clampi(time_bar_position - amount, 0, time_bar_start)
	Events.enemy_time_bar_changed.emit(_enemy_index, time_bar_position)
	if time_bar_position <= 0:
		time_bar_position = time_bar_start
		Events.enemy_time_bar_changed.emit(_enemy_index, time_bar_position)
		Events.enemy_time_bar_triggered.emit(_enemy_index, time_bar_skill_id)


# =========================================================
# 二阶段
# =========================================================

func _on_hp_changed(current: int, max_hp: int) -> void:
	if not _data or not _data.has_phase_two:
		return
	if _phase_two_activated:
		return
	if max_hp <= 0:
		return
	if float(current) / float(max_hp) <= _data.phase_two_hp_ratio:
		_activate_phase_two()


func _activate_phase_two() -> void:
	_phase_two_activated = true
	Events.append_battle_log("⚠ %s 进入了第二阶段！" % _data.enemy_name, "TURN")
	Log.d("[EnemyController] 二阶段触发: %s" % _data.enemy_name)

	# 加速时间条
	if _data.phase_two_time_bar_growth > 0 and time_bar_active:
		time_bar_tick += int(_data.phase_two_time_bar_growth)
		Log.d("[EnemyController] 二阶段时间条加速: tick=%d" % time_bar_tick)

	# AI 更激进
	if _ai:
		_ai.attack_weight += 2
		_ai.defend_weight = maxi(_ai.defend_weight - 1, 0)
		Log.d("[EnemyController] 二阶段AI: attack=%d, defend=%d" % [_ai.attack_weight, _ai.defend_weight])


# =========================================================
# AI 行动
# =========================================================

func _broadcast_initial_intent() -> void:
	if _ai == null or _data == null:
		push_warning("[EnemyController] _broadcast_initial_intent: AI 或 data 未初始化")
		return
	var context := { "enemy_turn_index": 0, "base_damage": _data.base_damage }
	var action: String = _ai.decide_action(context)
	var value: int = _data.base_damage if action == "attack" else 0
	Events.enemy_intent_changed.emit(_enemy_index, action, value)


func _on_turn_started(side) -> void:
	if side != Phase.Side.ENEMY:
		return
	# 时间条推进（每回合敌人回合开始时）
	if time_bar_active:
		var triggered := advance_time_bar()
		if triggered:
			# 时间条触发技能在此处理——实际技能结算由 listening 系统或外部处理
			pass
	# 不再自动开始行动 — 由 BattleController 按顺序逐个调用 execute_action()


## 执行一次敌方行动（由 BattleController 按顺序调用）
## 此方法为协程，调用方需 await
func execute_action() -> void:
	if _is_acting:
		return
	if _data == null or _ai == null:
		return
	# 已死亡的敌人不行动
	var life := get_parent().get_node_or_null("LifeComponent") as LifeComponent
	if life and life.is_dead():
		return

	_is_acting = true
	await get_tree().create_timer(maxf(action_delay_seconds, 0.0)).timeout

	var context := {
		"enemy_turn_index": _enemy_turn_index,
		"base_damage": _data.base_damage,
	}
	var action: String = _ai.decide_action(context)
	Log.d("[EnemyController] AI动作决策: action=%s, turn_index=%d" % [action, _enemy_turn_index])

	var intent_value: int = _data.base_damage
	Events.enemy_intent_changed.emit(_enemy_index, action, intent_value)

	if action == "defend":
		var block_amount := maxi(_data.base_damage, 0)
		Log.d("[EnemyController] %s 执行动作：防御 (+%d护甲)" % [_data.enemy_name, block_amount])
		Events.append_battle_log("%s 进入防御姿态 (+%d护甲)" % [_data.enemy_name, block_amount], "TURN")
		var block_comp = get_parent().get_node_or_null("BlockComponent")
		if block_comp and block_comp.has_method("add_block"):
			block_comp.add_block(block_amount)
	else:
		var damage := maxi(_data.base_damage, 0)
		Log.d("[EnemyController] %s 攻击玩家: %d" % [_data.enemy_name, damage])
		await BattleAPI.player_take_damage_async("enemy_%d" % _enemy_index, damage)

	Events.enemy_action_completed.emit(self, _enemy_index)

	# 下回合意图
	var next_context := {
		"enemy_turn_index": _enemy_turn_index + 1,
		"base_damage": _data.base_damage,
	}
	var next_action: String = _ai.decide_action(next_context)
	var next_value: int = _data.base_damage
	Events.enemy_intent_changed.emit(_enemy_index, next_action, next_value)

	_enemy_turn_index += 1
	_is_acting = false
	Log.d("[EnemyController] %s 行动完成" % _data.enemy_name)
