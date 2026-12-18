class_name PlayerController
extends Node

const PATTERN_ENGINE_SCRIPT := preload("res://Core/Pattern/pattern_engine.gd")
const SKILL_RESOLVER_SCRIPT := preload("res://Core/Resolver/skill_resolver.gd")
const CARD_STATUS_SERVICE := preload("res://Core/Cards/card_status_service.gd")
const CARD_TRANSFORM_SCRIPT := preload("res://Core/Cards/card_transform.gd")

# =========================================================
# 玩家战斗控制器
# 职责：管理玩家在战斗中的行为（抽牌/出牌/弃牌）
# 对标教程的 PlayerHandler
# =========================================================


# -------------------------
# 子系统
# -------------------------
var deck_manager: DeckManager
var hand_manager: HandManager
var pattern_engine = PATTERN_ENGINE_SCRIPT.new()
var skill_resolver = SKILL_RESOLVER_SCRIPT.new()
var current_phase: int = Phase.PlayerPhase.TURN_START
var non_single_used_this_turn := false

## 角色运行时状态（跨战斗持久，由外部注入或自动创建）
var character_stats: CharacterStats = null


# -------------------------
# 配置（fallback 默认值，当 character_stats 为空时使用）
# -------------------------
var cards_per_turn: int = 5
var max_hand_size: int = 8


# =========================================================
# 初始化
# =========================================================

func _ready() -> void:
	# 创建子系统的实例
	deck_manager = DeckManager.new()
	hand_manager = HandManager.new()
	deck_manager.name = "DeckManager"
	hand_manager.name = "HandManager"
	add_child(deck_manager)
	add_child(hand_manager)
	hand_manager.setup(deck_manager)

	Events.card_selected.connect(_on_card_selected)
	Events.card_unselected.connect(_on_card_unselected)
	Events.play_cards_requested.connect(_on_play_cards_requested)
	Events.skill_cast_requested.connect(_on_skill_cast_requested)
	Events.discard_cards_requested.connect(_on_discard_cards_requested)
	Events.phase_changed.connect(_on_phase_changed)
	Events.sort_hand_requested.connect(_on_sort_hand_requested)
	# 手牌变化 → 重算「持有时」卡牌状态
	Events.hand_changed.connect(_on_hand_changed_refresh_card_statuses)
	# 给手牌里的牌施加/移除「持有时」状态时也要立即重算
	Events.card_status_changed.connect(_on_card_status_changed_refresh_holds)


## 注入角色运行时状态（由 BattleController 在战斗开始前调用）
func set_character_stats(stats: CharacterStats) -> void:
	character_stats = stats
	if stats != null:
		skill_resolver.configure(stats.skill_slots)


## 获取每回合抽牌数（优先读 CharacterStats，fallback 用默认值）
func get_cards_per_turn() -> int:
	if character_stats:
		return character_stats.get_cards_per_turn()
	return cards_per_turn


## 获取手牌上限（优先读 CharacterStats，fallback 用默认值）
func get_max_hand_size() -> int:
	if character_stats:
		return character_stats.get_max_hand_size()
	return max_hand_size


## 角色弃牌保留数（回合结束弃牌时允许额外保留的牌数）
func get_discard_retain() -> int:
	if character_stats:
		return character_stats.get_discard_retain()
	return 0


## 弃牌阶段的基础上限 = 基础上限 + 角色弃牌保留数
func get_hand_limit_with_retain() -> int:
	return get_max_hand_size() + get_discard_retain()


# 初始化玩家牌组（战斗开始时调用）
# discard_data / destroyed_data 用于跨战斗持久化弃牌堆和销毁堆
func init_deck(deck_data: Array, discard_data: Array = [], destroyed_data: Array = []) -> void:
	deck_manager.init_deck(deck_data, discard_data, destroyed_data)
	Log.d("[PlayerController] 初始化牌组完成: 就绪=%d, 弃牌=%d, 销毁=%d" % [
		deck_data.size(), discard_data.size(), destroyed_data.size()
	])


# =========================================================
# 回合流程
# =========================================================

# 阶段变化时检查是否需要抽牌
func _on_phase_changed(phase) -> void:
	current_phase = phase

	if phase == Phase.PlayerPhase.TURN_START:
		non_single_used_this_turn = false
		Events.phase_advance_requested.emit()
		return

	if phase == Phase.PlayerPhase.DRAW:
		var cpt := get_cards_per_turn()
		var psc := get_node_or_null("StatusComponent")
		if psc and psc.has_method("get_status_stacks"):
			# 活力状态：每层多摸1张
			var vigor_stacks: int = psc.get_status_stacks("vigor")
			if vigor_stacks > 0:
				cpt += vigor_stacks
				Events.append_battle_log("活力：多摸 %d 张 → 本回合抽 %d" % [vigor_stacks, cpt], "HAND")
			# 虚损状态：每层少摸1张（至少摸0张）
			var fraying_stacks: int = psc.get_status_stacks("fraying")
			if fraying_stacks > 0:
				cpt = maxi(cpt - fraying_stacks, 0)
				Events.append_battle_log("虚损：少摸 %d 张 → 本回合抽 %d" % [fraying_stacks, cpt], "HAND")
				call_deferred("_remove_fraying_after_draw", psc)
		Log.d("[PlayerController] 进入 DRAW 阶段，每回合固定抽 %d 张" % cpt)
		Events.append_battle_log("玩家进入抽牌阶段（固定抽%d）" % cpt, "TURN")
		draw_cards(cpt)
		Events.phase_advance_requested.emit()
		return

	if phase == Phase.PlayerPhase.PLAY:
		Log.d("[PlayerController] 进入出牌阶段（单张不限，非单张仅一次）")
		Events.append_battle_log("玩家进入出牌阶段", "TURN")
		return

	if phase == Phase.PlayerPhase.DISCARD:
		# 基础上限 + 角色弃牌保留数（discard_retain）
		var mhs := get_hand_limit_with_retain()
		var retain := get_discard_retain()
		if retain > 0:
			Events.append_battle_log("角色特性：弃牌保留 +%d → 上限 %d" % [retain, mhs], "HAND")
		var psc := get_node_or_null("StatusComponent")
		if psc and psc.has_method("get_status_stacks"):
			# 压力状态：每层手牌上限-1
			var pressure_stacks: int = psc.get_status_stacks("pressure")
			if pressure_stacks > 0:
				mhs = maxi(mhs - pressure_stacks, 0)
				Events.append_battle_log("压力：手牌上限 -%d → %d" % [pressure_stacks, mhs], "HAND")
		Log.d("[PlayerController] 进入弃牌阶段，当前手牌=%d，上限=%d" % [hand_manager.get_card_count(), mhs])
		var discard_count := hand_manager.get_card_count() - mhs
		Events.append_battle_log("玩家进入弃牌阶段：手牌=%d/%d（需弃%d张）" % [hand_manager.get_card_count(), mhs, maxi(discard_count, 0)], "TURN")
		Events.discard_limit_set.emit(maxi(discard_count, 0))
		if hand_manager.get_card_count() <= mhs:
			Log.d("[PlayerController] 无需弃牌，自动结束回合")
			Events.append_battle_log("无需弃牌，自动结束回合", "TURN")
			Events.phase_advance_requested.emit()
		return

	if phase == Phase.PlayerPhase.TURN_END:
		_cleanse_all_corruption()
		Events.phase_advance_requested.emit()


## 虚损状态在摸牌阶段后移除
func _remove_fraying_after_draw(psc: Node) -> void:
	if psc and psc.has_method("get_statuses"):
		for st in psc.get_statuses():
			if st.data.id == "fraying":
				psc.remove_status(st)
				Log.d("[PlayerController] 虚损状态已移除（摸牌阶段结束）")
				break


## 回合结束：过期所有 until_turn_end 卡牌状态（污染等）
func _cleanse_all_corruption() -> void:
	var all_cards: Array = []
	if hand_manager != null:
		all_cards.append_array(hand_manager.get_cards())
	if deck_manager != null:
		all_cards.append_array(deck_manager.draw_pile)
		all_cards.append_array(deck_manager.discard_pile)

	var expired := CARD_STATUS_SERVICE.expire_cards(
		all_cards, CARD_TRANSFORM_SCRIPT.Duration.UNTIL_TURN_END
	)
	if expired > 0:
		Events.append_battle_log("回合结束：%d 张牌的临时状态已过期" % expired, "HAND")
		Log.d("[PlayerController] 回合结束卡牌状态过期: %d 张" % expired)


## 手牌变化 → 重算卡牌状态提供的玩家状态
func _on_hand_changed_refresh_card_statuses(_cards: Array) -> void:
	CARD_STATUS_SERVICE.refresh_while_held_hand(self)


## 卡牌状态变化 → 立即重算「持有时」状态（例如给手牌挂脆弱）
func _on_card_status_changed_refresh_holds(_card, _status) -> void:
	CARD_STATUS_SERVICE.refresh_while_held_hand(self)


# =========================================================
# 抽牌
# =========================================================

# 抽 N 张牌（MVP阶段同步抽牌，避免与自动阶段推进冲突）
func draw_cards(amount: int) -> void:
	var drawn := 0
	for i in range(amount):
		var card = deck_manager.draw_card()
		if card == null:
			if drawn > 0:
				Events.cards_drawn.emit(drawn)
			Log.d("[PlayerController] 牌库中断，无牌可抽")
			Events.append_battle_log("牌库中断，无牌可抽", "HAND")
			return

		hand_manager.add_card(card)
		drawn += 1

	if drawn > 0:
		Events.cards_drawn.emit(drawn)

	Log.d("[PlayerController] 抽牌阶段完成，当前手牌: %d" % hand_manager.get_card_count())
	Events.append_battle_log("抽牌完成：当前手牌=%d" % hand_manager.get_card_count(), "HAND")
	Events.player_hand_drawn.emit()

	# 腐蚀惩罚：抽到腐蚀牌时额外弃 1 张
	_check_corruption_draw_penalty()


## 腐蚀抽牌惩罚：手牌中有腐蚀牌时，额外弃掉最右边一张
func _check_corruption_draw_penalty() -> void:
	var hand_cards: Array = hand_manager.get_cards()
	var has_corrupted := false
	for card in hand_cards:
		if card is CardInstance and card.corrupted:
			has_corrupted = true
			break
	if not has_corrupted:
		return
	if hand_cards.is_empty():
		return
	# 弃掉最右边一张（非腐蚀优先，避免连锁）
	var to_discard = null
	for i in range(hand_cards.size() - 1, -1, -1):
		var card = hand_cards[i]
		if card is CardInstance and not card.corrupted:
			to_discard = card
			break
	if to_discard == null:
		to_discard = hand_cards.back()
	hand_manager.remove_card(to_discard)
	deck_manager.discard_card(to_discard, "corruption_penalty")
	Events.append_battle_log("⚠ 腐蚀惩罚：抽到腐蚀牌，额外弃 1 张！", "HAND")
	Log.d("[PlayerController] 腐蚀惩罚：额外弃牌 %s" % to_discard.id)


# =========================================================
# 出牌（MVP 临时空实现，后续补）
# =========================================================

# 尝试打出一张牌
func play_card(card) -> bool:
	# 检查手牌中是否有这张牌
	if not card in hand_manager.get_cards():
		return false
	
	# 从手牌移除
	hand_manager.remove_card(card)
	# 放入弃牌堆
	deck_manager.discard_card(card, "played")
	# 广播出牌事件
	Events.card_played.emit(card)
	return true


# 打出当前选中的牌组（Day3）
func _on_play_cards_requested(cards: Array) -> void:
	request_skill_cast(cards)


func _on_skill_cast_requested(cards: Array, target_context: Dictionary) -> void:
	request_skill_cast(cards, target_context)


func _on_card_selected(_card: CardData) -> void:
	# 选中逻辑由 HandUI 处理，这里仅接收通知
	pass


func _on_card_unselected(_card: CardData) -> void:
	# 取消选中逻辑由 HandUI 处理，这里仅接收通知
	pass


func request_skill_cast(cards: Array, target_context: Dictionary = {}, forced: bool = false) -> bool:
	if not forced and current_phase != Phase.PlayerPhase.PLAY:
		Log.d("[PlayerController] 当前不在出牌阶段")
		Events.pattern_error_requested.emit("当前不是出牌阶段")
		return false

	if cards.is_empty():
		return false

	if not forced:
		# 锁定牌：牌型辨识时视为不存在，留在手牌
		var playable_cards: Array = []
		for c in cards:
			if c is CardInstance and c.is_play_blocked():
				Events.append_battle_log("%s 被封印，无法参与牌型" % c.get_short_text(), "HAND")
				continue
			playable_cards.append(c)
		if playable_cards.is_empty():
			Log.d("[PlayerController] 选中的牌全部被封印")
			Events.pattern_error_requested.emit("选中的牌被封印，无法打出")
			return false
		cards = playable_cards

		# 缝合检查：缝合牌不能单独打出，要么不出，要么至少同时打出 2 张缝合牌
		var stitched_selected := 0
		for sc in cards:
			if sc is CardInstance and CARD_STATUS_SERVICE.has(sc, "stitched"):
				stitched_selected += 1
		if stitched_selected == 1:
			Events.append_battle_log("缝合牌不能单独打出，需至少与另一张缝合牌一起打出！", "HAND")
			Events.pattern_error_requested.emit("缝合牌不能单独打出，需再选一张缝合牌")
			Log.d("[PlayerController] 缝合牌不足 2 张 (%d)" % stitched_selected)
			return false

	# 腐蚀检查：腐蚀牌可以出，但效果减半
	var has_corrupted := false
	for card in cards:
		if card is CardInstance and card.corrupted:
			has_corrupted = true
			break
	if has_corrupted:
		Events.append_battle_log("⚠ 腐蚀牌参与牌型，效果减半！", "SKILL")
		Log.d("[PlayerController] 腐蚀牌参与牌型，效果将减半")

	# 支持"多牌型候选"：UI 可指定本次使用的牌型（如同花顺选顺子）；默认取最高优先级
	var pattern_type: int = int(target_context.get("pattern_type", -1))
	if pattern_type <= 0:
		pattern_type = pattern_engine.detect(cards)
	if pattern_type == PatternTypes.Type.INVALID:
		Log.d("[PlayerController] 非法牌型，无法打出")
		Events.pattern_error_requested.emit("所选牌不构成有效牌型")
		return false

	# 抑制检查：有抑制状态时不能打非单张牌型
	if not forced and pattern_type != PatternTypes.Type.SINGLE:
		var psc := get_node_or_null("StatusComponent")
		if psc and psc.has_method("get_status_stacks") and psc.get_status_stacks("suppress") > 0:
			Log.d("[PlayerController] 抑制状态：无法打出非单张牌型")
			Events.append_battle_log("抑制：无法打出非单张牌型！", "STATUS")
			Events.pattern_error_requested.emit("抑制中：无法打出非单张牌型")
			return false

	var skill_data: Skill = skill_resolver.get_skill_for_pattern(pattern_type, cards)
	if not forced and not _has_required_target(skill_data, target_context):
		Log.d("[PlayerController] 当前技能缺少目标，无法打出: %s" % skill_data.skill_name)
		Events.pattern_error_requested.emit("该技能需要先选择目标")
		return false

	var status_comp := get_node_or_null("StatusComponent")
	var bound_on_skill: bool = status_comp != null \
		and status_comp.has_method("has_extra_discard_on_skill") \
		and status_comp.has_extra_discard_on_skill()

	if not forced and pattern_type != PatternTypes.Type.SINGLE:
		if non_single_used_this_turn:
			Log.d("[PlayerController] 本回合非单张牌型已使用过一次")
			Events.pattern_error_requested.emit("本回合只能使用一次非单张牌型技能")
			return false
		non_single_used_this_turn = true

	# Demo 0.3：按“牌型 -> 技能 -> 效果”链路统一结算
	var resolve_context = {
		"source": "player_skill",
		"player_controller": self,
		"deck_manager": deck_manager,
		"hand_manager": hand_manager,
		"effect_stack": get_effect_stack(),
		"corruption_penalty": has_corrupted,
		"character_stats": character_stats,
		"cards": cards.duplicate(),
	}
	for key in target_context.keys():
		resolve_context[key] = target_context[key]
	# 锁定牌已被过滤，确保下游拿到的是实际打出的牌
	resolve_context["cards"] = cards.duplicate()

	# 卡牌状态：打出时效果（在牌型技能结算之前）
	await CARD_STATUS_SERVICE.trigger_on_play(cards, resolve_context)

	# 受伤：非单张牌型技能额外削减护盾
	_apply_wounded_penalty(pattern_type)

	# 钩子3（主动型JQK）：单张且为主动型牌时，按 use_special 标志决定
	if pattern_type == PatternTypes.Type.SINGLE:
		var active_card := cards[0] as CardData
		if active_card and active_card.special and active_card.special.has_active():
			var use_special: bool = resolve_context.get("use_special", true)
			if use_special:
				_execute_active_skill(active_card, resolve_context)
				for c in cards:
					play_card(c)
					_apply_card_status_play_penalty(c, cards)
				await _flush_time_axis()
				if bound_on_skill:
					status_comp.discard_for_skill(true)
				Log.d("[PlayerController] 卡牌特殊效果使用完毕: %s" % active_card.get_short_text())
				return true
			# use_special=false → 走普通单张技能

	await skill_resolver.resolve_played_cards(cards, pattern_type, resolve_context)

	for c in cards:
		play_card(c)
		_apply_card_status_play_penalty(c, cards)

	if bound_on_skill:
		status_comp.discard_for_skill(true)

	await _flush_time_axis()

	Log.d("[PlayerController] 已打出 %d 张，牌型=%s" % [cards.size(), PatternTypes.to_text(pattern_type)])
	return true


## 受伤：打出非单张牌型技能时，按层数额外削减护盾
func _apply_wounded_penalty(pattern_type: int) -> void:
	if pattern_type == PatternTypes.Type.SINGLE:
		return
	var sc := get_node_or_null("StatusComponent")
	if sc == null or not sc.has_method("get_extra_block_loss_on_pattern_skill"):
		return
	var loss := int(sc.get_extra_block_loss_on_pattern_skill())
	if loss <= 0:
		return
	var stripped := int(BattleAPI.strip_block(self, loss))
	if stripped > 0:
		Events.append_battle_log("受伤：护盾额外减少 %d 点。" % stripped, "STATUS")


## 卡牌状态“封锁”：打出后额外随机弃 1 张手牌
func _apply_card_status_play_penalty(card, played_cards: Array) -> void:
	if not CARD_STATUS_SERVICE.requires_extra_discard_on_play(card):
		return
	if hand_manager == null:
		return
	if hand_manager.discard_one_random_excluding(played_cards, "card_status_blockade"):
		Events.append_battle_log("封锁：额外随机弃 1 张手牌。", "CARD_STATUS")
	else:
		Events.append_battle_log("封锁：手牌不足，无法额外弃牌。", "CARD_STATUS")


## 玩家技能/效果栈结束后，执行被排队的时间轴到点技能
func _flush_time_axis() -> void:
	var battle = get_parent()
	if battle != null and battle.has_method("flush_time_axis_triggers"):
		await battle.flush_time_axis_triggers()


## 执行主动型牌的特殊技能（由 SkillTokenUI 切换/拖拽触发，不再弹窗）
func _execute_active_skill(card: CardData, resolve_context: Dictionary) -> void:
	var sp: CardSpecialData = card.special
	var stack: EffectStack = skill_resolver.effect_stack
	var effects: Array = sp.active_sequence.create_effects()
	var ctx := resolve_context.duplicate()
	ctx["targets"] = _resolve_active_targets(card, resolve_context)
	ctx["source_node"] = self
	for i in range(effects.size() - 1, -1, -1):
		stack.push(effects[i], ctx)
	await stack.resolve_all()


func _resolve_active_targets(_card: CardData, context: Dictionary) -> Array:
	# 主动型牌目标：默认取 enemy_target（单体）或玩家自身
	if context.has("enemy_target") and context.get("enemy_target") != null:
		return [context.get("enemy_target")]
	return [self]


func _on_discard_cards_requested(cards: Array) -> void:
	if current_phase != Phase.PlayerPhase.DISCARD:
		Log.d("[PlayerController] 当前不在弃牌阶段")
		return

	if cards.is_empty():
		return

	for c in cards:
		if c in hand_manager.get_cards():
			hand_manager.remove_card(c)
			deck_manager.discard_card(c, "discard_phase")

	var hand_count := hand_manager.get_card_count()
	# 重新计算当前上限（pressure 衰减、♦J 持效等都可能变化）
	var current_mhs := get_hand_limit_with_retain()
	var psc := get_node_or_null("StatusComponent")
	if psc and psc.has_method("get_status_stacks"):
		var pressure_stacks: int = psc.get_status_stacks("pressure")
		if pressure_stacks > 0:
			current_mhs = maxi(current_mhs - pressure_stacks, 0)
	Log.d("[PlayerController] 弃牌后手牌=%d, 当前上限=%d" % [hand_count, current_mhs])

	if hand_count <= current_mhs:
		Log.d("[PlayerController] 弃牌完成，自动结束回合")
		Events.phase_advance_requested.emit()
	else:
		# 还需要继续弃牌 → 重新发射 discard_limit_set 同步更新 HandUI 的 _discard_limit
		var remaining := hand_count - current_mhs
		Log.d("[PlayerController] 仍需弃牌 %d 张，更新 discard_limit" % remaining)
		Events.discard_limit_set.emit(remaining)


## 理牌请求：按 rank 降序 + 花色(♠♥♣♦) 排序
func _on_sort_hand_requested() -> void:
	hand_manager.sort_hand()
	Log.d("[PlayerController] 理牌完成")


func _has_required_target(skill_data: Skill, target_context: Dictionary) -> bool:
	var target_type := skill_data.get_target_type_key()
	match target_type:
		"single_enemy":
			return target_context.get("enemy_target") != null
		_:
			return true


func get_effect_stack() -> EffectStack:
	return skill_resolver.effect_stack


## 被敌方「牵绳提线」控制：随机打出一张手牌
func force_play_random_hand_card() -> bool:
	if hand_manager == null:
		return false
	var hand: Array = hand_manager.get_cards()
	if hand.is_empty():
		return false
	var picked = hand[RunManager.rand_int(hand.size())]
	var target_context := {}
	var battle := get_parent()
	if battle != null and battle.has_method("get_enemy_controllers"):
		var living_enemies: Array = []
		for ctrl in battle.get_enemy_controllers():
			if ctrl == null:
				continue
			var node = ctrl.get_parent()
			var life = node.get_node_or_null("LifeComponent")
			if life == null or not life.is_dead():
				living_enemies.append(node)
		if not living_enemies.is_empty():
			target_context["enemy_target"] = living_enemies[RunManager.rand_int(living_enemies.size())]
			target_context["enemy_targets"] = living_enemies
	return await request_skill_cast([picked], target_context, true)


## 暴露手牌管理器（供外部效果读取手牌）
func get_hand_manager() -> HandManager:
	return hand_manager
