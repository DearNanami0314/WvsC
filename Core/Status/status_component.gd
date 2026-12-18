class_name StatusComponent
extends Node

# =========================================================
# 状态组件 (Demo 0.7)
# 职责：挂载在角色/怪物节点下，管理所有 Status 的施加、触发、移除
# 约定：
#   - PERIODIC 触发器由自身监听 Events 信号驱动（中毒/狂暴等）
#   - REACTIVE 触发器预连接已知信号，触发时遍历匹配（荆棘等）
#   - MANUAL 触发器由外部通过 trigger_manual() 调用
#   - "随释放者回合衰减"由 decays_caster_turn 字段标记，统一 _decay_caster_statuses 处理
# =========================================================

const PhaseScript := preload("res://Core/Turn/phase.gd")

# -------------------------
# 运行时变量
# -------------------------
var _statuses: Array[Status] = []
var _periodic_registry: Dictionary = {}  # event_name -> Array[{status, trigger}]
var _manual_registry: Dictionary = {}    # trigger_id -> {status, trigger}
var _reactive_registry: Dictionary = {}  # signal_name -> Array[{status, trigger}]

var effect_stack: EffectStack
var owner_side: int = Phase.Side.PLAYER

# 注入引用（供效果执行时使用）
var _player_controller: Node
var _deck_manager: Node

# 状态变化信号（StatusBarUI 监听刷新）
signal statuses_changed


# =========================================================
# 生命周期
# =========================================================

func _ready() -> void:
	# PERIODIC 驱动：监听回合开始信号 + 阶段信号
	Events.turn_started.connect(_on_turn_started)
	Events.phase_changed.connect(_on_phase_changed)
	# turn_ended 不再处理状态衰减（旧 _tick_durations 已删除）
	# 衰减统一在 _on_turn_started → _decay_caster_statuses 处理

	# REACTIVE 驱动：预连接已知信号
	Events.damage_dealt.connect(_on_damage_dealt)
	Events.heal_applied.connect(_on_heal_applied)
	Events.cards_drawn.connect(_on_cards_drawn)
	Events.enemy_died.connect(_on_enemy_died)


# =========================================================
# 依赖注入
# =========================================================

func setup(stack: EffectStack, player_ctrl: Node, deck_mgr: Node, side: int) -> void:
	effect_stack = stack
	_player_controller = player_ctrl
	_deck_manager = deck_mgr
	owner_side = side


# =========================================================
# 施加状态
# =========================================================

func apply_status(status_data: StatusData, stacks: int = 1, source: Node = null, caster_side: int = -1, decay_delay: int = 0, source_id: String = "", force_stack: bool = false, ignore_max_stacks: bool = false, duration_turns: int = -1, damage_type_id: String = "") -> void:
	if status_data == null:
		return
	# 0 或负数统一按常驻处理，避免“持续 0 回合却永不消失”的歧义
	if duration_turns <= 0:
		duration_turns = -1

	# 运行时伤害类型优先；否则使用状态模板的默认类型
	var resolved_type := damage_type_id.strip_edges()
	if resolved_type.is_empty():
		resolved_type = str(status_data.damage_type_id).strip_edges()
	if not resolved_type.is_empty():
		if resolved_type.to_lower() == "physical":
			# 保留伤害组标记（挥砍/穿刺/钝击），供「免疫 物理」等词条使用
			resolved_type = "physical"
		else:
			resolved_type = DamageTypes.normalize(resolved_type)

	var existing: Status = _find_status_by_source(status_data.id, source_id, resolved_type)

	if existing != null:
		# 通用叠加：MAX 系状态重复施加取较高数值，不叠加
		if status_data.stack_behavior == StatusData.StackBehavior.REFRESH \
				and status_data.stack_aggregation == StatusData.StackAggregation.MAX:
			existing.current_stacks = maxi(existing.current_stacks, stacks)
		# 已有该状态 → 按 StackBehavior 处理
		if status_data.stack_behavior == StatusData.StackBehavior.STACK or force_stack:
			var cap: int = 2147483647 if ignore_max_stacks else status_data.max_stacks
			existing.current_stacks = mini(existing.current_stacks + stacks, cap)
		# REFRESH: 层数不变
		# 更新释放者侧别（最新施加者覆盖，用于衰减时机）
		if caster_side >= 0:
			existing.caster_side = caster_side
		# 衰减延迟取 max(旧, 新)，避免被覆盖丢失保护
		existing.decay_delay = maxi(existing.decay_delay, decay_delay)
		# 持续时间单独计算：-1 = 永久；有限时间只延长不缩短
		if existing.remaining_turns >= 0:
			if duration_turns < 0:
				existing.remaining_turns = -1
			elif duration_turns > 0:
				existing.remaining_turns = maxi(existing.remaining_turns, duration_turns)
		Log.d("[StatusComponent] 刷新状态: %s, stacks=%d, delay=%d, duration=%d" % [status_data.status_name, existing.current_stacks, existing.decay_delay, existing.remaining_turns])
		statuses_changed.emit()
		if status_data.is_strong_control:
			_break_maintained_statuses_for_owner(get_parent())
		return

	# 新状态
	var status := status_data.create_instance(stacks, duration_turns)
	status.caster_side = caster_side
	status.decay_delay = decay_delay
	status.source_id = source_id
	status.damage_type_id = resolved_type
	status.owner_component = self
	_statuses.append(status)

	# 注册触发器
	for trigger: StatusTrigger in status_data.triggers:
		match trigger.trigger_type:
			StatusTrigger.TriggerType.PERIODIC:
				_register_periodic(status, trigger)
			StatusTrigger.TriggerType.REACTIVE:
				_register_reactive(status, trigger)
			StatusTrigger.TriggerType.MANUAL:
				_register_manual(status, trigger)

	# 执行施加效果
	var context := _build_effect_context(status, source)
	_push_effects(status_data.on_apply_effects, context)

	Log.d("[StatusComponent] 施加状态: %s, stacks=%d/%d, caster_side=%d, delay=%d" % [status_data.status_name, status.current_stacks, status_data.max_stacks, caster_side, decay_delay])
	Events.append_battle_log("施加 %s (%d 层)" % [status_data.status_name, status.current_stacks], "STATUS")
	statuses_changed.emit()
	if status_data.is_strong_control:
		_break_maintained_statuses_for_owner(get_parent())


# =========================================================
# 移除状态
# =========================================================

## 返回当前所有状态的快照（供 DamageEffect 等读取修正值）
func get_statuses() -> Array[Status]:
	return _statuses.duplicate()


func get_status_stacks(status_id: String) -> int:
	# 保持原语义：同状态按各自的 stack_aggregation 汇总
	return get_status_value(status_id)


## 非单张牌型技能触发的额外护盾损失（按层数累计）
func get_extra_block_loss_on_pattern_skill() -> int:
	var total := 0
	for status in _statuses:
		if status == null or status.data == null:
			continue
		total += maxi(status.data.extra_block_loss_on_pattern_skill, 0) * status.current_stacks
	return total


## 当前是否应该在“打出技能”后额外弃牌（由 StatusData 开关控制）
func has_extra_discard_on_skill() -> bool:
	return _has_extra_discard("extra_discard_on_skill")


## 当前是否应该在“受到攻击”后额外弃牌
func has_extra_discard_on_attacked() -> bool:
	return _has_extra_discard("extra_discard_on_attacked")


## 打出技能后的额外弃牌；force=true 用于“施法前已束缚”的快照
func discard_for_skill(force: bool = false) -> bool:
	if not force and not has_extra_discard_on_skill():
		return false
	return _discard_owner_one("bound_skill")


## 受到攻击后的额外弃牌
func discard_for_attacked() -> bool:
	if not has_extra_discard_on_attacked():
		return false
	return _discard_owner_one("bound_attacked")


func _has_extra_discard(field: String) -> bool:
	for status in _statuses:
		if status == null or status.data == null:
			continue
		if bool(status.data.get(field)):
			return true
	return false


## 玩家弃手牌；敌人弃当前计划手牌。层数不影响次数，只触发一次。
func _discard_owner_one(reason: String) -> bool:
	if owner_side == PhaseScript.Side.PLAYER:
		var hand_manager = _player_controller.get("hand_manager") if _player_controller != null else null
		if hand_manager != null and hand_manager.has_method("discard_one_random"):
			Events.append_battle_log("束缚：额外弃 1 张手牌", "STATUS")
			return bool(hand_manager.discard_one_random(reason))

	var enemy_controller = get_parent().get_node_or_null("EnemyController") if get_parent() != null else null
	if enemy_controller != null and enemy_controller.has_method("discard_might"):
		Events.append_battle_log("束缚：敌人从威势中额外弃 1 张牌", "STATUS")
		# 怪物没有手牌；弃牌统一转化为弃威势牌，async + replan 延后执行
		enemy_controller.call_deferred("discard_might", 1, true)
		return true
	return false


## 是否拥有某状态（不看层数/伤害类型）
func has_status(status_id: String) -> bool:
	for status in _statuses:
		if status.data != null and status.data.id == status_id:
			return true
	return false


## 外部修改状态后手动刷新 UI（强韧等直接改层的效果）
func notify_changed() -> void:
	statuses_changed.emit()


## 通用状态取值：按 StatusData.stack_aggregation 处理同名多实例。
## damage_type_id 非空时，只统计该伤害类型的实例。
func get_status_value(status_id: String, damage_type_id: String = "") -> int:
	var want_type := ""
	if not damage_type_id.strip_edges().is_empty():
		want_type = DamageTypes.normalize(damage_type_id)

	var total := 0
	for status in _statuses:
		if status.data == null or status.data.id != status_id:
			continue
		if not _damage_type_matches(_status_damage_type(status), want_type):
			continue

		match status.data.stack_aggregation:
			StatusData.StackAggregation.SUM:
				total += status.current_stacks
			StatusData.StackAggregation.MAX:
				total = maxi(total, status.current_stacks)
			StatusData.StackAggregation.UNIQUE:
				return 1
	return total


## 汇总某伤害类型上的弱点 / 抗力 / 免疫。
## 具体叠加规则由各状态的 stack_aggregation 决定，伤害逻辑不单独处理多个抗力。
func get_damage_interaction(damage_type: String) -> Dictionary:
	var type_id := DamageTypes.normalize(damage_type)
	return {
		"weakness": get_status_value("weakness", type_id),
		"resistance": get_status_value("resistance", type_id),
		"immunity": get_status_value("immunity", type_id) > 0,
	}


## 状态的运行时伤害类型；优先运行时覆盖，其次模板默认值
func _status_damage_type(status: Status) -> String:
	var raw := status.damage_type_id
	if raw.strip_edges().is_empty():
		raw = str(status.data.damage_type_id)
	raw = raw.strip_edges()
	if raw.is_empty():
		return ""
	if raw.to_lower() == "physical":
		# 伤害组标记：命中所有物理类型
		return "physical"
	return DamageTypes.normalize(raw)


## 伤害类型匹配：空查询=不限；精确匹配；physical 组命中所有物理类型
func _damage_type_matches(instance_type: String, want_type: String) -> bool:
	if want_type.is_empty():
		return true
	if instance_type == want_type:
		return true
	if instance_type == "physical" and DamageTypes.is_physical(want_type):
		return true
	return false


## 在进入易伤等乘区之前，对一次伤害应用弱点/抗力/免疫。
## 免疫 → 0；否则 max(原值 + 弱点 - 抗力, 0)。
func modify_incoming_damage(amount: int, damage_type: String) -> int:
	var interaction := get_damage_interaction(damage_type)
	if bool(interaction.immunity):
		return 0
	return maxi(amount + int(interaction.weakness) - int(interaction.resistance), 0)


func get_status_instance(status_id: String, source_id: String = "") -> Status:
	for status in _statuses:
		if status == null or status.data == null or status.data.id != status_id:
			continue
		if source_id.is_empty() or status.source_id == source_id:
			return status
	return null


func remove_status(status: Status) -> void:
	if status == null or not _statuses.has(status):
		return

	var peer = status.link_peer
	status.link_peer = null
	if peer != null:
		peer.link_peer = null

	# 清理注册表
	_cleanup_periodic(status)
	_cleanup_reactive(status)
	_cleanup_manual(status)

	# 执行移除效果
	var context := _build_effect_context(status)
	_push_effects(status.data.on_remove_effects, context)

	Log.d("[StatusComponent] 移除状态: %s" % status.data.status_name)
	Events.append_battle_log("%s 已移除" % status.data.status_name, "STATUS")
	statuses_changed.emit()
	_statuses.erase(status)

	if peer != null:
		var peer_comp = peer.owner_component
		if peer_comp != null and is_instance_valid(peer_comp) and peer_comp.has_method("remove_status"):
			peer_comp.remove_status(peer)


## 维持者的 HP：怪物取 EnemyLifeComponent.max_hp；玩家按牌库总数（抽牌堆+弃牌堆+手牌）
func _entity_hp_value(node: Node) -> int:
	if node == null:
		return 0
	var life = node.get_node_or_null("LifeComponent")
	if life != null:
		return int(life.max_hp)
	var dm = node.get("deck_manager")
	if dm != null:
		var total := 0
		var draw_pile = dm.get("draw_pile")
		if draw_pile is Array:
			total += (draw_pile as Array).size()
		var discard_pile = dm.get("discard_pile")
		if discard_pile is Array:
			total += (discard_pile as Array).size()
		var hm = node.get("hand_manager")
		if hm != null:
			if hm.has_method("get_card_count"):
				total += int(hm.get_card_count())
			else:
				var cards = hm.get("cards")
				if cards is Array:
					total += (cards as Array).size()
		return total
	return 0


func _break_maintained_statuses_for_owner(owner_node: Node) -> void:
	for st in _statuses.duplicate():
		if not _statuses.has(st) or st.data == null or not st.data.is_maintained:
			continue
		if st.maintainer_node == owner_node:
			Events.append_battle_log("维持被打断：%s" % st.data.status_name, "STATUS")
			remove_status(st)


func _on_enemy_died(index: int) -> void:
	var expected := "Enemy_%d" % index
	for st in _statuses.duplicate():
		if not _statuses.has(st) or st.data == null or not st.data.is_maintained:
			continue
		var maintainer = st.maintainer_node
		if maintainer == null or not is_instance_valid(maintainer) or maintainer.name == expected:
			remove_status(st)


# =========================================================
# PERIODIC 触发
# =========================================================

func _on_periodic_event(event_name: String) -> void:
	if effect_stack == null:
		return

	var entries: Array = _periodic_registry.get(event_name, [])
	if entries.is_empty():
		return

	# 先收集所有要触发的效果，再统一衰减层数
	# （避免衰减后 min_stacks 检查影响同批次其他状态）
	var triggered: Array[Status] = []
	for entry in entries:
		var st: Status = entry.status
		var trigger: StatusTrigger = entry.trigger
		if st.current_stacks < trigger.min_stacks:
			continue

		var context := _build_effect_context(st)
		var repeat_count := 1 if (not trigger.scale_with_stacks or _all_effects_are_dot(trigger.effects)) else st.current_stacks
		_push_effects(trigger.effects, context, repeat_count)
		triggered.append(st)

	# 衰减层数（中毒等 DOT 状态：每 tick 减 tick_decay 层）
	var any_decayed := false
	for st in triggered:
		if st.data.tick_decay > 0:
			var prev := st.current_stacks
			st.current_stacks = maxi(st.current_stacks - st.data.tick_decay, 0)
			Log.d("[StatusComponent] tick 衰减: %s, stacks=%d→%d" % [st.data.status_name, prev, st.current_stacks])
			any_decayed = true
			# 层数归零 → 移除状态
			if st.current_stacks == 0:
				remove_status(st)

	# 层数变化但未归零时也要刷新 UI（remove_status 已自会 emit）
	if any_decayed:
		statuses_changed.emit()

	if effect_stack.is_empty():
		return

	# 入口点调用 resolve_all() — 支持连锁
	await effect_stack.resolve_all()


# =========================================================
# MANUAL 触发
# =========================================================

func trigger_manual(trigger_id: String) -> bool:
	var entry: Dictionary = _manual_registry.get(trigger_id, {})
	if entry.is_empty():
		return false

	var st: Status = entry.status
	var trigger: StatusTrigger = entry.trigger

	if st.current_stacks < trigger.min_stacks:
		return false

	var context := _build_effect_context(st)
	_push_effects(trigger.effects, context, st.current_stacks)

	_cleanup_manual(st)
	_statuses.erase(st)
	_cleanup_periodic(st)
	_cleanup_reactive(st)

	Events.append_battle_log("手动触发: %s.%s" % [st.data.status_name, trigger_id], "STATUS")

	if effect_stack != null:
		await effect_stack.resolve_all()
	return true


# =========================================================
# 信号回调 — PERIODIC 驱动 + 释放者回合衰减
# =========================================================

func _on_turn_started(side: int) -> void:
	# 1. 释放者回合衰减 — 不论 owner_side 是什么，只要 side 匹配 caster_side 就衰减
	# 例如：玩家给敌人施加易伤（caster_side=PLAYER），敌人 StatusComponent(owner_side=ENEMY)
	#       在玩家回合开始(PLAYER)时也要衰减（caster_side==side==PLAYER）
	# _decay_caster_statuses 内部已用 caster_side 匹配过滤
	_decay_caster_statuses(side)
	# 2. 携带者回合开始 → 独立持续时间 -1；到 0 移除
	if side != owner_side:
		return
	_decay_status_durations()
	# 3. PERIODIC trigger → 只在携带者自己回合开始时触发（中毒等伤害由携带者承担）
	await _on_periodic_event("turn_start")
	# 4. 持续时间归零时 on_remove_effects 可能压栈（如亡魂 → force_death）
	if effect_stack != null and not effect_stack.is_empty():
		await effect_stack.resolve_all()


## 释放者回合开始时衰减：遍历所有 decays_caster_turn=true 且 caster_side 匹配的状态
## 固定 -1 层，归零则移除
## decay_delay > 0 时先减 delay 跳过本次衰减（保护刚施加的状态）
func _decay_caster_statuses(side: int) -> void:
	var to_remove: Array[Status] = []
	var any_changed := false
	for st in _statuses:
		if not st.data.decays_caster_turn:
			continue
		# 卡牌「持有时」提供的玩家状态由重算管理，不按回合衰减
		# （打出时提供的状态用 cardstatus:play:，仍正常衰减）
		if str(st.source_id).begins_with("cardstatus:hand:"):
			continue
		# caster_side = -1（未设置）按携带者自己的回合衰减（兼容旧调用）
		if st.caster_side >= 0 and st.caster_side != side:
			continue
		# delay > 0：跳过本次衰减，只消耗 delay
		if st.decay_delay > 0:
			st.decay_delay -= 1
			Log.d("[StatusComponent] 跳过衰减 %s (delay→%d)" % [st.data.status_name, st.decay_delay])
			continue
		var prev := st.current_stacks
		st.current_stacks = maxi(st.current_stacks - 1, 0)
		Log.d("[StatusComponent] 衰减状态: %s, stacks=%d→%d (caster_side=%d)" % [
			st.data.status_name, prev, st.current_stacks, st.caster_side
		])
		any_changed = true
		if st.current_stacks == 0:
			to_remove.append(st)

	for st in to_remove:
		remove_status(st)

	# 只要发生了衰减（包括层数减少未归零），都发射信号刷新 UI
	if any_changed:
		statuses_changed.emit()


## 独立持续时间倒计时：只在携带者回合开始时 -1
func _decay_status_durations() -> void:
	var to_remove: Array[Status] = []
	var any_changed := false
	for st in _statuses:
		if st.remaining_turns <= 0:
			continue
		st.remaining_turns -= 1
		any_changed = true
		if st.remaining_turns == 0:
			to_remove.append(st)

	for st in to_remove:
		remove_status(st)
	if any_changed and to_remove.is_empty():
		statuses_changed.emit()


func _on_phase_changed(phase: int) -> void:
	# 只处理玩家自身阶段事件（draw_phase/play_phase/discard_phase/turn_end）
	# turn_start 由 _on_turn_started 统一处理（含 owner_side 过滤），
	# 这里跳过 TURN_START 避免与 turn_started 重复触发 PERIODIC 状态（否则中毒等
	# 会在玩家回合开始时被错误地多结算一次，且会让敌方身上的中毒在玩家回合也被触发）
	if phase == Phase.PlayerPhase.TURN_START:
		return
	var phase_name := _phase_to_event_name(phase)
	if phase_name.is_empty():
		return
	_on_periodic_event(phase_name)


# =========================================================
# 信号回调 — REACTIVE 驱动（预连接）
# =========================================================

func _on_damage_dealt(source: String, target: String, amount: int, final_amount: int, _damage_type: String = DamageTypes.SLASH) -> void:
	# 走时轴：具体技能或普通攻击都会走普通伤害，排除 DoT / 环境
	# 0 伤害（闪避/安全）不触发任何反击
	if final_amount <= 0:
		return
	# 维持状态：施加者受到大伤害时打断关联状态
	for st in _statuses.duplicate():
		if not _statuses.has(st) or st.data == null or not st.data.is_maintained:
			continue
		var maintainer = st.maintainer_node
		if maintainer == null or not is_instance_valid(maintainer):
			remove_status(st)
			continue
		if maintainer.name != target:
			continue
		var hp_value := _entity_hp_value(maintainer)
		if hp_value <= 0:
			continue
		var threshold := maxi(int(ceil(float(hp_value) / 10.0)), 1)
		if final_amount >= threshold:
			Events.append_battle_log("维持被打断：%s 受到大伤害" % st.data.status_name, "STATUS")
			remove_status(st)
	# 束缚：持有者受到攻击时额外弃 1 张手牌
	if _is_owner_target(target) and not source.begins_with("status:"):
		discard_for_attacked()
	_dispatch_reactive("damage_dealt", {"source": source, "target": target, "amount": amount, "final_amount": final_amount})


func _on_heal_applied(amount: int, actual: int) -> void:
	_dispatch_reactive("heal_applied", {"amount": amount, "actual": actual})


func _on_cards_drawn(count: int) -> void:
	_dispatch_reactive("cards_drawn", {"count": count})


# =========================================================
# 内部实现
# =========================================================

func _find_status_by_source(id: String, source_id: String, damage_type_id: String = "") -> Status:
	for status in _statuses:
		if status.data.id != id or status.source_id != source_id:
			continue
		if damage_type_id.is_empty() or _status_damage_type(status) == damage_type_id:
			return status
	return null


## 移除所有 source_id 以 prefix 开头的状态（用于整体撤销某来源的效果，如持有效果）
## 返回移除数量
func remove_by_source_prefix(prefix: String) -> int:
	if prefix.is_empty():
		return 0
	var to_remove: Array[Status] = []
	for status in _statuses:
		if status.source_id.begins_with(prefix):
			to_remove.append(status)
	for status in to_remove:
		remove_status(status)
	return to_remove.size()


func _find_status(id: String) -> Status:
	for status in _statuses:
		if status.data.id == id:
			return status
	return null


func _register_periodic(status: Status, trigger: StatusTrigger) -> void:
	var event := trigger.event_name
	if event.is_empty():
		return

	if not _periodic_registry.has(event):
		_periodic_registry[event] = []
	_periodic_registry[event].append({"status": status, "trigger": trigger})


func _register_reactive(status: Status, trigger: StatusTrigger) -> void:
	var sig := trigger.signal_name
	if sig.is_empty():
		return

	if not _reactive_registry.has(sig):
		_reactive_registry[sig] = []
	_reactive_registry[sig].append({"status": status, "trigger": trigger})


func _register_manual(status: Status, trigger: StatusTrigger) -> void:
	var tid := trigger.trigger_id
	if tid.is_empty():
		return
	_manual_registry[tid] = {"status": status, "trigger": trigger}


func _cleanup_periodic(status: Status) -> void:
	for event in _periodic_registry.keys():
		var entries: Array = _periodic_registry[event]
		for i in range(entries.size() - 1, -1, -1):
			if entries[i].status == status:
				entries.remove_at(i)
		if entries.is_empty():
			_periodic_registry.erase(event)


func _cleanup_reactive(status: Status) -> void:
	for sig in _reactive_registry.keys():
		var entries: Array = _reactive_registry[sig]
		for i in range(entries.size() - 1, -1, -1):
			if entries[i].status == status:
				entries.remove_at(i)
		if entries.is_empty():
			_reactive_registry.erase(sig)


func _cleanup_manual(status: Status) -> void:
	for tid in _manual_registry.keys():
		var entry: Dictionary = _manual_registry[tid]
		if entry.status == status:
			_manual_registry.erase(tid)
			break


func _dispatch_reactive(signal_name: String, signal_args: Dictionary) -> void:
	var entries: Array = _reactive_registry.get(signal_name, [])
	if entries.is_empty():
		return

	for entry in entries:
		var st: Status = entry.status
		var trigger: StatusTrigger = entry.trigger
		if st.current_stacks < trigger.min_stacks:
			continue

		var context := _build_effect_context(st)
		# 合并信号参数到上下文
		for key in signal_args:
			context[key] = signal_args[key]

		# 荆棘等反弹类效果：根据伤害来源修正 targets
		if signal_name == "damage_dealt":
			# 只在自身受击时反弹（防止链式自触发）
			var target_name: String = str(signal_args.get("target", ""))
			if not _is_owner_target(target_name):
				continue
			var dmg_source: String = str(signal_args.get("source", ""))
			var reflect_target: Node = _resolve_damage_source_node(dmg_source)
			# 反弹目标必须是伤害来源（敌人）；无法解析来源则不反弹
			if reflect_target == null:
				continue
			# 反弹目标 = 伤害来源（敌人），而非携带者
			context["targets"] = [reflect_target]
			# 覆盖source为状态来源，防止反弹伤害再次触发荆棘
			context["source"] = "status:%s" % st.data.id
			# 按层数重复反弹效果
			_push_effects(trigger.effects, context, st.current_stacks)
		else:
			_push_effects(trigger.effects, context)

	# 立即结算所有反应效果，防止堆积到下一轮
	if effect_stack != null:
		await effect_stack.resolve_all()


## 检查 trigger.effects 是否全部为 DotDamageEffect
## 用于 _on_periodic_event 判断走合并路径还是分层路径
func _all_effects_are_dot(configs: Array[ConfiguredEffect]) -> bool:
	if configs.is_empty():
		return false
	for config: ConfiguredEffect in configs:
		if config == null or config.effect_script_path.is_empty():
			continue
		# 比较路径后缀，不依赖全局 class_name 注册顺序
		if not config.effect_script_path.ends_with("dot_damage_effect.gd"):
			return false
	return true


## 将 ConfiguredEffect 列表转为 BaseEffect 实例并逆序压入栈
## repeat_count: 重复次数（PERIODIC 触发器传入 stacks 数，on_apply 传入 1）
func _push_effects(configs: Array[ConfiguredEffect], context: Dictionary, repeat_count: int = 1) -> void:
	if effect_stack == null:
		return

	var effects: Array[BaseEffect] = []
	for config: ConfiguredEffect in configs:
		if config == null or config.effect_script_path.is_empty():
			continue
		var effect_script = load(config.effect_script_path)
		if effect_script == null:
			continue
		for _rep in range(repeat_count):
			var effect: BaseEffect = effect_script.new()
			effect.setup(config.params)
			effects.append(effect)

	# 逆序压入（和 SkillResolver 一致）
	for i in range(effects.size() - 1, -1, -1):
		effect_stack.push(effects[i], context)


func _build_effect_context(status: Status, source_override: Node = null) -> Dictionary:
	# PERIODIC 触发器（中毒/虚损等）默认目标 = 携带者自身（状态组件的父节点）
	# 例如：敌人身上的中毒 → 伤害敌人；玩家身上的中毒 → 伤害玩家
	var owner_node := get_parent()
	var ctx := {
		"source": str(source_override) if source_override else "status:%s" % status.data.id,
		"status_data": status.data,
		"status_stacks": status.current_stacks,
		"player_controller": _player_controller,
		"deck_manager": _deck_manager,
		"targets": [owner_node] if owner_node != null else [],
		"source_node": owner_node,
	}
	return ctx


func _phase_to_event_name(phase: int) -> String:
	match phase:
		Phase.PlayerPhase.TURN_START:
			return "turn_start"
		Phase.PlayerPhase.DRAW:
			return "draw_phase"
		Phase.PlayerPhase.PLAY:
			return "play_phase"
		Phase.PlayerPhase.DISCARD:
			return "discard_phase"
		Phase.PlayerPhase.TURN_END:
			return "turn_end"
		_:
			return ""


## 根据伤害来源字符串解析对应的节点
## "enemy_0" → EnemyContainer 下的 Enemy_0 节点
## "player_skill" / "status:xxx" / 其他 → 返回 null（不反弹）
func _resolve_damage_source_node(source: String) -> Node:
	# 只处理敌人来源（格式 "enemy_N"）
	if not source.begins_with("enemy_"):
		return null
	# 解析索引
	var suffix := source.substr(6)
	if not suffix.is_valid_int():
		return null
	var idx := suffix.to_int()
	# 从场景树查找 EnemyContainer/Enemy_N
	var ml = Engine.get_main_loop()
	if ml == null:
		return null
	var root = ml.get("root") as Node
	if root == null:
		return null
	var battle = root.get_node_or_null("Battle")
	if battle == null:
		return null
	var container = battle.get_node_or_null("BattlefieldLayer/EnemyContainer")
	if container == null:
		return null
	# 敌人节点名 = "Enemy_" + idx
	return container.get_node_or_null("Enemy_" + str(idx))


## 检查伤害目标是否是本 StatusComponent 的拥有者
## 荆棘等反弹效果只在自身受击时触发，防止链式自触发
func _is_owner_target(target_name: String) -> bool:
	var parent_node = get_parent()
	if parent_node == null:
		return false
	return parent_node.name == target_name