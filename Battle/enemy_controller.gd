class_name EnemyController
extends Node

# =========================================================
# 敌方战斗控制器 (Demo 1.4 怪物牌型机制)
# 职责：
#   - 每回合从自己的怪物牌堆抽 "威势" 张牌
#   - 按技能优先级把牌拆成牌型，依次结算技能效果
#   - 管理时间条（到 0 触发触发型技能）与 Boss 二阶段
# 多敌人实例各自独立运行，每个敌人持有自己的 MonsterDeck
# =========================================================

@export var action_delay_seconds: float = 0.3

const ENEMY_TURN_PLANNER := preload("res://Core/Combat/enemy_turn_planner.gd")
const EFFECT_STACK_SCRIPT := preload("res://Core/Resolver/effect_stack.gd")
const ENEMY_SKILL_REGISTRY := preload("res://Generated/enemy_skill_registry.gd")

var _is_acting := false
var _enemy_turn_index := 0
var _enemy_index: int = 0
var _data: EnemyData
var _monster_deck: MonsterDeck = null
var _player_controller: Node = null
var _battle_controller: Node = null
var _effect_stack: EffectStack = null
var _might_bonus := 0

# 时间轴 token（P3：共享轴，token 由 BattleController 注册）
var time_bar_active: bool = false
var time_bar_position: int = -1
var time_bar_start: int = -1
var time_bar_tick: int = 1               # legacy；共享轴按轮末固定推进
var time_bar_skill_id: String = ""
## 二阶段额外推进（原 phase_two_time_bar_growth）
var time_bar_extra_tick: int = 0
## 待执行的时间轴技能队列（效果栈为空时 flush）
var _pending_time_axis_skills: Array[String] = []

## 技能伤害窗口：只统计该技能造成的实际伤害，用于时间轴推进
var _tracking_time_axis_damage := false
var _time_axis_skill_damage := 0

## 已规划（玩家回合开始时抽牌并规划）但尚未执行的出招
var _planned_plan: Array = []
var _planned_hand: Array = []
var _has_plan := false
## 规划进行中（防止并发重复抽牌）
var _planning := false

# 二阶段
var _phase_two_activated := false


func setup(data: EnemyData, enemy_index: int, monster_deck: MonsterDeck = null, player_controller: Node = null, battle_controller: Node = null) -> void:
	if data == null:
		push_error("[EnemyController] setup: enemy_data 为空")
		return
	_data = data
	_enemy_index = enemy_index
	_monster_deck = monster_deck if monster_deck != null else MonsterDeck.new()
	_player_controller = player_controller
	_battle_controller = battle_controller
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

	# 时间轴 token 由 BattleController 在词条 setup 后注册（ChaosFactor）
	# 这里不再根据 data.time_bar_start 自动启用

	# 监听 HP 变化（二阶段触发）
	var life_comp = get_parent().get_node_or_null("LifeComponent")
	if life_comp and life_comp.has_signal("hp_changed"):
		life_comp.hp_changed.connect(_on_hp_changed)

	Events.turn_started.connect(_on_turn_started)
	Events.enemy_died.connect(_on_enemy_died)
	if not Events.damage_dealt.is_connected(_on_damage_dealt):
		Events.damage_dealt.connect(_on_damage_dealt)
	call_deferred("_broadcast_initial_intent")


func is_acting() -> bool:
	return _is_acting


func get_enemy_index() -> int:
	return _enemy_index


func get_battle_controller():
	return _battle_controller


## 当前威势（基础值 + 战斗内加成）
func get_might() -> int:
	return int(_data.might) + _might_bonus if _data != null else 0


func add_might_bonus(amount: int) -> void:
	if amount == 0:
		return
	_might_bonus += amount
	_broadcast_intent()


## 词条组件（BattleController / UI 查询用）
func get_trait_component():
	return get_parent().get_node_or_null("EnemyTraitComponent")


## 原地进化：替换数据、回满 HP、刷新词条/立绘，并结束当前回合剩余旧计划
func apply_evolution(new_data: EnemyData) -> void:
	if new_data == null:
		return
	_data = new_data
	_might_bonus = 0
	_planned_plan = []
	_planned_hand = []
	_has_plan = false
	var owner_node := get_parent()
	var life := owner_node.get_node_or_null("LifeComponent") as EnemyLifeComponent
	if life != null:
		life.max_hp = new_data.max_hp
		life.current_hp = new_data.max_hp
	var trait_comp = owner_node.get_node_or_null("EnemyTraitComponent")
	if trait_comp != null:
		trait_comp.setup(new_data, self, _player_controller, _enemy_index)
		var trait_bar = owner_node.get_node_or_null("EnemyTraitBar")
		if trait_bar != null:
			trait_bar.setup(trait_comp, _enemy_index)
	var enemy_ui = owner_node.get_node_or_null("EnemyUI")
	if enemy_ui != null and enemy_ui.has_method("apply_enemy_data"):
		enemy_ui.apply_enemy_data(new_data)
	_broadcast_intent()


## 强制打出威势中的一张随机牌：尝试匹配单张技能，否则只消耗该牌
func force_play_random_might_card() -> bool:
	if _data == null or _planned_hand.is_empty() or _monster_deck == null:
		return false
	var idx := RunManager.rand_int(_planned_hand.size())
	var card = _planned_hand[idx]
	_planned_hand.remove_at(idx)
	if card == null:
		return false
	var skill = _find_single_skill_for_card(card)
	if skill != null:
		await _execute_skill(skill, [card])
	_monster_deck.discard([card])
	if _has_plan:
		await replan()
	elif not _planned_hand.is_empty():
		_has_plan = true
		await replan()
	return true


func _find_single_skill_for_card(card):
	if card == null or not (card is CardData) or _data == null:
		return null
	var suits := CardData.Suit.keys()
	var suit_int := int((card as CardData).suit)
	var suit_name := str(suits[suit_int]).to_upper() if suit_int >= 0 and suit_int < suits.size() else ""
	for s in _data.skills:
		if s == null or int(s.pattern_type) != PatternTypes.Type.SINGLE:
			continue
		if s.allowed_suits.is_empty():
			return s
		for raw in s.allowed_suits:
			if str(raw).strip_edges().to_upper() == suit_name:
				return s
	return null


## 技能伤害窗口：累计该敌人当前技能造成的实际伤害
func _on_damage_dealt(source: String, _target: String, _amount: int, final_amount: int, _damage_type: String) -> void:
	if not _tracking_time_axis_damage or final_amount <= 0:
		return
	if source == "enemy_%d" % _enemy_index:
		_time_axis_skill_damage += final_amount


## 敌人死亡：隐藏头顶威势格牌条，并丢弃其已抽出的手牌（避免牌从自己的牌堆流失）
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


func get_enemy_data() -> EnemyData:
	return _data


## 弃掉威势手牌（默认从最前面；random=true 随机）；成功后重算计划
func discard_planned(count: int, random: bool = false) -> int:
	if not _has_plan or count <= 0:
		return 0
	var n := mini(count, _planned_hand.size())
	if n <= 0:
		return 0
	if random:
		RunManager.shuffle_array(_planned_hand)
	var picked: Array = []
	for _i in range(n):
		picked.append(_planned_hand.pop_front())
	if _monster_deck != null:
		_monster_deck.discard(picked)
	await replan()
	return n


## 怪物没有手牌；敌方所有“弃手牌”统一弃威势（planned might）里的牌
func discard_might(count: int, random: bool = false) -> int:
	return await discard_planned(count, random)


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
# 时间轴 token（共享轴）
# =========================================================

func setup_time_axis(start: int, skill_id: String) -> void:
	time_bar_active = true
	time_bar_start = clampi(start, 1, 12)
	time_bar_position = time_bar_start
	time_bar_skill_id = skill_id
	Events.enemy_time_bar_changed.emit(_enemy_index, time_bar_position)
	Log.d("[EnemyController] %s 时间轴 token: start=%d, skill=%s" % [
		_data.enemy_name if _data else "?", time_bar_start, skill_id
	])


func set_axis_position(position: int) -> void:
	if not time_bar_active:
		return
	time_bar_position = clampi(position, 0, maxi(time_bar_start, 0))
	Events.enemy_time_bar_changed.emit(_enemy_index, time_bar_position)


func queue_time_axis_skill(skill_id: String) -> void:
	if skill_id.strip_edges().is_empty():
		return
	_pending_time_axis_skills.append(skill_id)
	Events.enemy_time_bar_triggered.emit(_enemy_index, skill_id)
	Log.d("[EnemyController] %s 时间轴到点: %s" % [_data.enemy_name if _data else "?", skill_id])


## 执行排队的时间轴技能（由 BattleController 在效果栈为空时调用）
func execute_time_axis_triggers() -> void:
	while not _pending_time_axis_skills.is_empty():
		if is_time_axis_dead():
			_pending_time_axis_skills.clear()
			return
		var skill_id: String = _pending_time_axis_skills.pop_front()
		await _execute_trigger_skill(skill_id)


func is_time_axis_dead() -> bool:
	var life := get_parent().get_node_or_null("LifeComponent")
	return life != null and life.is_dead()


func get_time_bar_extra_tick() -> int:
	return time_bar_extra_tick


func get_time_axis_skill_name() -> String:
	var s = _find_skill_by_id(time_bar_skill_id)
	if s != null and s.get("skill_name") != null:
		return str(s.skill_name)
	return time_bar_skill_id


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

	# 二阶段额外推进（共享轴：只有该 token 额外前进）
	if _data.phase_two_time_bar_growth > 0 and time_bar_active:
		time_bar_extra_tick += int(_data.phase_two_time_bar_growth)
		Log.d("[EnemyController] 二阶段时间轴额外推进: +%d" % time_bar_extra_tick)


# =========================================================
# 意图 / 回合
# =========================================================

func _broadcast_initial_intent() -> void:
	_broadcast_intent()


## 广播意图：抽牌随机，无法预告具体招，只显示威势
func _broadcast_intent() -> void:
	if _data == null:
		return
	Events.enemy_intent_changed.emit(_enemy_index, "might", get_might())


func _on_turn_started(side) -> void:
	if side != Phase.Side.ENEMY:
		return
	# 时间轴推进改到「一轮结束」由 BattleController 统一处理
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
	var might := get_might()
	if bar != null:
		bar.begin_turn(might)
	var hand: Array = _monster_deck.draw(might)
	Log.d("[EnemyController] %s 抽牌 %d 张 (威势=%d)" % [_data.enemy_name, hand.size(), might])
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
	# 时间轴触发由 BattleController 在效果栈为空时统一 flush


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
		if _battle_controller != null and _battle_controller.has_method("flush_time_axis_triggers"):
			await _battle_controller.flush_time_axis_triggers()
		if _battle_controller != null and bool(_battle_controller.get("is_battle_over")):
			break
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
	var qualifies: bool = skill.pattern_type != PatternTypes.Type.SINGLE \
		and skill.pattern_type != PatternTypes.Type.INVALID
	var effects: Array = []
	if skill.has_method("create_effects"):
		effects = skill.create_effects()
	if effects.is_empty():
		return

	_tracking_time_axis_damage = qualifies
	_time_axis_skill_damage = 0

	var ctx := _build_context(skill, cards)
	var status_comp = get_parent().get_node_or_null("StatusComponent")
	var bound_on_skill: bool = status_comp != null \
		and status_comp.has_method("has_extra_discard_on_skill") \
		and status_comp.has_extra_discard_on_skill()
	# LIFO 压栈
	for i in range(effects.size() - 1, -1, -1):
		_effect_stack.push(effects[i], ctx)

	var cards_text := ""
	for c in cards:
		if c is CardData:
			cards_text += (c as CardData).get_short_text()
	Events.append_battle_log("%s 打出了%s：%s" % [_data.enemy_name, skill.skill_name, cards_text], "TURN")
	await _effect_stack.resolve_all()

	if bound_on_skill:
		status_comp.discard_for_skill(true)

	_tracking_time_axis_damage = false
	if qualifies and _time_axis_skill_damage > 0 and _battle_controller != null:
		var axis = _battle_controller.get("time_axis")
		if axis != null and axis.is_active():
			axis.advance(1, "enemy_skill")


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
	var registry_skill = ENEMY_SKILL_REGISTRY.get_entry(skill_id)
	return registry_skill if registry_skill is EnemySkill else null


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
		"battle_controller": _battle_controller,
	}


func _resolve_targets(target_type: int) -> Array:
	match target_type:
		Skill.TargetType.SELF:
			return [get_parent()]
		Skill.TargetType.PLAYER:
			return [_player_controller] if _player_controller != null else []
		_:
			return []
