class_name EnemyController
extends Node

# =========================================================
# 敌方战斗控制器 (Demo 1.4 怪物牌型机制)
# 职责：
#   - 每回合从共享怪物牌堆抽 "威势" 张牌
#   - 按技能优先级把牌拆成牌型，依次结算技能效果
#   - 管理时间条（到 0 触发触发型技能）与 Boss 二阶段
# 多敌人实例各自独立运行，但共享同一副 MonsterDeck
# =========================================================

@export var action_delay_seconds: float = 0.3

const ENEMY_TURN_PLANNER := preload("res://Core/Combat/enemy_turn_planner.gd")
const EFFECT_STACK_SCRIPT := preload("res://Core/Resolver/effect_stack.gd")

var _is_acting := false
var _enemy_turn_index := 0
var _enemy_index: int = 0
var _data: EnemyData
var _monster_deck: MonsterDeck = null
var _player_controller: Node = null
var _effect_stack: EffectStack = null

# 时间条
var time_bar_active: bool = false
var time_bar_position: int = -1
var time_bar_start: int = -1
var time_bar_tick: int = 1
var time_bar_skill_id: String = ""
## 本回合待执行的时间条触发技能（在 _on_turn_started 标记，execute_action 串行执行）
var _pending_time_bar_skill: String = ""

## 已规划（玩家回合开始时抽牌并规划）但尚未执行的出招
var _planned_plan: Array = []
var _planned_hand: Array = []
var _has_plan := false
## 规划进行中（防止并发重复抽牌）
var _planning := false

# 二阶段
var _phase_two_activated := false


func setup(data: EnemyData, enemy_index: int, monster_deck: MonsterDeck = null, player_controller: Node = null) -> void:
	if data == null:
		push_error("[EnemyController] setup: enemy_data 为空")
		return
	_data = data
	_enemy_index = enemy_index
	_monster_deck = monster_deck
	_player_controller = player_controller
	# 全战斗共用同一个 EffectStack（重入守卫保证只有最外层驱动 pop）
	if player_controller != null and player_controller.has_method("get_effect_stack"):
		_effect_stack = player_controller.get_effect_stack()
	else:
		_effect_stack = EFFECT_STACK_SCRIPT.new()

	# 通知 UI 当前索引
	var enemy_ui = get_parent().get_node_or_null("EnemyUI") as EnemyUI
	if enemy_ui:
		enemy_ui.set_enemy_index(enemy_index)

	Log.d("[EnemyController] 初始化: %s (index=%d), 威势=%d, 技能=%d" % [
		data.enemy_name, enemy_index, data.might, data.skills.size()
	])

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
	Events.enemy_died.connect(_on_enemy_died)
	call_deferred("_broadcast_initial_intent")


func is_acting() -> bool:
	return _is_acting


## 敌人死亡：隐藏头顶威势格牌条，并丢弃其已抽出的手牌（避免牌从共享牌堆流失）
func _on_enemy_died(index: int) -> void:
	if index != _enemy_index:
		return
	_discard_planned_hand()
	var bar = _get_card_bar()
	if bar != null and bar.has_method("hide_bar"):
		bar.hide_bar()


## 丢弃"已规划但未执行"的手牌（不改变已执行部分）
func _discard_planned_hand() -> void:
	if not _has_plan:
		return
	if _monster_deck != null and not _planned_hand.is_empty():
		_monster_deck.discard(_planned_hand)
	_planned_plan = []
	_planned_hand = []
	_has_plan = false


# =========================================================
# 威势手牌操作（供效果使用）
# =========================================================

func get_planned_hand_size() -> int:
	return _planned_hand.size()


func get_planned_hand() -> Array:
	return _planned_hand.duplicate()


## 弃掉威势手牌（默认从最前面；random=true 随机）；成功后重算计划
func discard_planned(count: int, random: bool = false) -> int:
	if not _has_plan or count <= 0:
		return 0
	var n := mini(count, _planned_hand.size())
	if n <= 0:
		return 0
	if random:
		_planned_hand.shuffle()
	var picked: Array = []
	for _i in range(n):
		picked.append(_planned_hand.pop_front())
	if _monster_deck != null:
		_monster_deck.discard(picked)
	await replan()
	return n


## 从怪物牌堆给威势补牌；成功后重算计划
func refill_planned(count: int) -> int:
	if not _has_plan or count <= 0 or _monster_deck == null:
		return 0
	var drawn: Array = _monster_deck.draw(count)
	if drawn.is_empty():
		return 0
	_planned_hand.append_array(drawn)
	await replan()
	return drawn.size()


## 用当前手牌重算计划并刷新 UI（不重新抽牌）
func replan() -> void:
	if _data == null or not _has_plan:
		return
	var planner = ENEMY_TURN_PLANNER.new()
	_planned_plan = planner.plan(_planned_hand, _data.skills)

	var names: Array = []
	for entry in _planned_plan:
		var s = entry.get("skill")
		if s != null:
			names.append(str(s.skill_name))
	var plan_text := ""
	for i in range(names.size()):
		if i > 0:
			plan_text += " → "
		plan_text += str(names[i])

	_broadcast_intent()

	var bar = _get_card_bar()
	if bar != null:
		bar.begin_turn(_planned_hand.size())
		for c in _planned_hand:
			await bar.add_card(c)
		if bar.has_method("show_plan"):
			bar.show_plan(plan_text)
		if not _planned_plan.is_empty():
			var first = _planned_plan[0]
			if bar.has_method("highlight_pattern"):
				await bar.highlight_pattern(first.get("cards", []))
			var fs = first.get("skill")
			if fs != null:
				bar.show_skill_name(str(fs.skill_name))
		else:
			bar.hide_skill_name()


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


# =========================================================
# 意图 / 回合
# =========================================================

func _broadcast_initial_intent() -> void:
	_broadcast_intent()


## 广播意图：抽牌随机，无法预告具体招，只显示威势
func _broadcast_intent() -> void:
	if _data == null:
		return
	Events.enemy_intent_changed.emit(_enemy_index, "might", _data.might)


func _on_turn_started(side) -> void:
	if side != Phase.Side.ENEMY:
		return
	# 时间条推进（仅标记待触发技能，实际执行放到 execute_action 串行进行，
	# 避免与敌方行动序列并发抢占玩家的受伤选择流程）
	if time_bar_active:
		if advance_time_bar():
			_pending_time_bar_skill = time_bar_skill_id
	# 具体行动由 BattleController 按顺序调用 execute_action()


# =========================================================
# 行动
# =========================================================

## 玩家回合开始前：抽"威势"张 + 规划出招，并把"行动计划"提前展示给玩家
## 由 BattleController 在玩家回合开始时逐个敌人串行调用（协程，需 await）
func plan_turn() -> void:
	if _data == null or _has_plan or _planning:
		return
	var life := get_parent().get_node_or_null("LifeComponent") as LifeComponent
	if life and life.is_dead():
		return
	if _monster_deck == null:
		push_warning("[EnemyController] 无怪物牌堆，%s 无法规划" % _data.enemy_name)
		return
	_planning = true

	var bar = _get_card_bar()

	# 1. 抽 "威势" 张（可视化：生成威势格并逐张填入）
	if bar != null:
		bar.begin_turn(_data.might)
	var hand: Array = _monster_deck.draw(_data.might)
	Log.d("[EnemyController] %s 抽牌 %d 张 (威势=%d)" % [_data.enemy_name, hand.size(), _data.might])
	for c in hand:
		if bar != null:
			await bar.add_card(c)
		await get_tree().create_timer(0.12).timeout

	# 2. 规划出招（按技能优先级拆牌型）
	var planner = ENEMY_TURN_PLANNER.new()
	_planned_hand = hand
	_planned_plan = planner.plan(hand, _data.skills)
	_has_plan = true

	# 3. 提前展示行动计划（技能名序列 + 高亮第一个即将触发的牌型）
	var names: Array = []
	for entry in _planned_plan:
		var s = entry.get("skill")
		if s != null:
			names.append(str(s.skill_name))
	var plan_text := ""
	for i in range(names.size()):
		if i > 0:
			plan_text += " → "
		plan_text += str(names[i])
	if bar != null:
		if bar.has_method("show_plan"):
			bar.show_plan(plan_text)
		if not _planned_plan.is_empty():
			var first = _planned_plan[0]
			await bar.highlight_pattern(first.get("cards", []))
			var fs = first.get("skill")
			if fs != null:
				bar.show_skill_name(str(fs.skill_name))
	if not plan_text.is_empty():
		Log.s("%s 的行动计划：%s" % [_data.enemy_name, plan_text], "TURN")
	_planning = false


## 执行已规划好的敌方行动（玩家回合结束后由 BattleController 按顺序调用），协程，需 await
func execute_action() -> void:
	if _is_acting:
		return
	if _data == null:
		return
	# 已死亡的敌人：丢弃其已抽出的手牌，不行动
	var life := get_parent().get_node_or_null("LifeComponent") as LifeComponent
	if life and life.is_dead():
		_discard_planned_hand()
		return
	if _monster_deck == null:
		push_warning("[EnemyController] 无怪物牌堆，%s 跳过行动" % _data.enemy_name)
		return

	# 兜底：若玩家回合开始未规划，则现在补规划
	if not _has_plan:
		await plan_turn()

	_is_acting = true
	await get_tree().create_timer(maxf(action_delay_seconds, 0.0)).timeout

	var bar = _get_card_bar()

	# 时间条触发技能（串行，先于计划出招）
	if not _pending_time_bar_skill.is_empty():
		var trigger_id := _pending_time_bar_skill
		_pending_time_bar_skill = ""
		await _execute_trigger_skill(trigger_id)

	# 依次结算（可视化：把牌型移到最前高亮 → 显示技能名 → 结算 → 移除）
	var played: Array = []
	for entry in _planned_plan:
		var skill = entry.get("skill")
		var cards: Array = entry.get("cards", [])
		if bar != null:
			await bar.highlight_pattern(cards)
			if skill != null:
				bar.show_skill_name(str(skill.skill_name))
		await get_tree().create_timer(0.45).timeout
		await _execute_skill(skill, cards)
		if bar != null:
			await bar.consume_pattern(cards)
		for c in cards:
			played.append(c)

	# 未被打出的牌一并入弃牌堆（正常会被单张技能兜底消耗）
	for c in _planned_hand:
		if not played.has(c):
			played.append(c)
	_monster_deck.discard(played)

	if bar != null:
		bar.end_turn()

	_planned_plan = []
	_planned_hand = []
	_has_plan = false

	_enemy_turn_index += 1
	_broadcast_intent()
	Events.enemy_action_completed.emit(self, _enemy_index)
	_is_acting = false
	Log.d("[EnemyController] %s 行动完成 (打出 %d 张)" % [_data.enemy_name, played.size()])


func _get_card_bar():
	var parent := get_parent()
	if parent == null:
		return null
	return parent.get_node_or_null("EnemyCardBar")


## 执行一个技能（cards 为消耗的牌，仅用于日志/上下文）
func _execute_skill(skill, cards: Array) -> void:
	if skill == null:
		return
	var effects: Array = []
	if skill.has_method("create_effects"):
		effects = skill.create_effects()
	if effects.is_empty():
		return

	var ctx := _build_context(skill, cards)
	# LIFO 压栈
	for i in range(effects.size() - 1, -1, -1):
		_effect_stack.push(effects[i], ctx)

	var cards_text := ""
	for c in cards:
		if c is CardData:
			cards_text += (c as CardData).get_short_text()
	Events.append_battle_log("%s 打出【%s】%s" % [_data.enemy_name, skill.skill_name, cards_text], "TURN")
	await _effect_stack.resolve_all()


## 时间条触发的"触发型技能"（无牌型）
func _execute_trigger_skill(skill_id: String) -> void:
	var skill = _find_skill_by_id(skill_id)
	if skill == null:
		Log.d("[EnemyController] 时间条技能未找到: %s" % skill_id)
		return
	await _execute_skill(skill, [])


func _find_skill_by_id(skill_id: String):
	if _data == null or skill_id.is_empty():
		return null
	for s in _data.skills:
		if s != null and str(s.id) == skill_id:
			return s
	return null


# =========================================================
# 上下文
# =========================================================

func _build_context(skill, _cards: Array) -> Dictionary:
	var target_type: int = int(skill.target_type) if skill != null else 1
	var targets: Array = _resolve_targets(target_type)
	var deck_manager = null
	var hand_manager = null
	if _player_controller != null:
		deck_manager = _player_controller.get("deck_manager")
		hand_manager = _player_controller.get("hand_manager")
	return {
		"targets": targets,
		"source": "enemy_%d" % _enemy_index,
		"source_node": get_parent(),
		"caster_side": Phase.Side.ENEMY,
		"player_controller": _player_controller,
		"deck_manager": deck_manager,
		"hand_manager": hand_manager,
		"effect_stack": _effect_stack,
		"enemy_controller": self,
	}


func _resolve_targets(target_type: int) -> Array:
	match target_type:
		Skill.TargetType.SELF:
			return [get_parent()]
		Skill.TargetType.PLAYER:
			return [_player_controller] if _player_controller != null else []
		_:
			return []
