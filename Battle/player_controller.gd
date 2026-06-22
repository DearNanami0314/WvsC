class_name PlayerController
extends Node

const PATTERN_ENGINE_SCRIPT := preload("res://Core/Pattern/pattern_engine.gd")
const SKILL_RESOLVER_SCRIPT := preload("res://Core/Resolver/skill_resolver.gd")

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


# -------------------------
# 配置
# -------------------------
# 每回合抽牌数（从 GameConfig 读取）
var cards_per_turn: int = 5
var max_hand_size: int = 8


# =========================================================
# 初始化
# =========================================================

func _ready() -> void:
	# 创建子系统的实例
	deck_manager = DeckManager.new()
	hand_manager = HandManager.new()
	hand_manager.setup(deck_manager)
	
	# 添加为子节点（这样它们会在场景中）
	add_child(deck_manager)
	add_child(hand_manager)
	
	# 连接阶段变化 → 在 DRAW 阶段抽牌
	Events.phase_changed.connect(_on_phase_changed)
	# 连接“打出选中牌组”请求
	Events.play_cards_requested.connect(_on_play_cards_requested)
	Events.skill_cast_requested.connect(_on_skill_cast_requested)
	# 连接“弃置选中牌组”请求
	Events.discard_cards_requested.connect(_on_discard_cards_requested)


# 初始化玩家牌组（战斗开始时调用）
func init_deck(deck_data: Array) -> void:
	deck_manager.init_deck(deck_data)
	print("[PlayerController] 初始化牌组完成，数量: %d" % deck_data.size())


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
		print("[PlayerController] 进入 DRAW 阶段，每回合固定抽 %d 张" % cards_per_turn)
		Events.append_battle_log("玩家进入抽牌阶段（固定抽%d）" % cards_per_turn)
		draw_cards(cards_per_turn)
		Events.phase_advance_requested.emit()
		return

	if phase == Phase.PlayerPhase.PLAY:
		print("[PlayerController] 进入出牌阶段（单张不限，非单张仅一次）")
		Events.append_battle_log("玩家进入出牌阶段")
		return

	if phase == Phase.PlayerPhase.DISCARD:
		print("[PlayerController] 进入弃牌阶段，当前手牌=%d，上限=%d" % [hand_manager.get_card_count(), max_hand_size])
		Events.append_battle_log("玩家进入弃牌阶段：手牌=%d/%d" % [hand_manager.get_card_count(), max_hand_size])
		if hand_manager.get_card_count() <= max_hand_size:
			print("[PlayerController] 无需弃牌，自动结束回合")
			Events.append_battle_log("无需弃牌，自动结束回合")
			Events.phase_advance_requested.emit()
		return

	if phase == Phase.PlayerPhase.TURN_END:
		Events.phase_advance_requested.emit()


# =========================================================
# 抽牌
# =========================================================

# 抽 N 张牌（MVP阶段同步抽牌，避免与自动阶段推进冲突）
func draw_cards(amount: int) -> void:
	for i in range(amount):
		var card = deck_manager.draw_card()
		if card == null:
			print("[PlayerController] 抽牌中断：无牌可抽")
			Events.append_battle_log("抽牌中断：无牌可抽")
			return

		hand_manager.add_card(card)

	print("[PlayerController] 抽牌阶段完成，当前手牌: %d" % hand_manager.get_card_count())
	Events.append_battle_log("抽牌完成：当前手牌=%d" % hand_manager.get_card_count())
	Events.player_hand_drawn.emit()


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


func request_skill_cast(cards: Array, target_context: Dictionary = {}) -> bool:
	if current_phase != Phase.PlayerPhase.PLAY:
		print("[PlayerController] 当前不在出牌阶段")
		return false

	if cards.is_empty():
		return false

	var pattern_type: int = pattern_engine.detect(cards)
	if pattern_type == PatternTypes.Type.INVALID:
		print("[PlayerController] 非法牌型，无法打出")
		return false

	var skill_data: Skill = skill_resolver.get_skill_for_pattern(pattern_type)
	if not _has_required_target(skill_data, target_context):
		print("[PlayerController] 当前技能缺少目标，无法结算: %s" % skill_data.skill_name)
		return false

	if pattern_type != PatternTypes.Type.SINGLE:
		if non_single_used_this_turn:
			print("[PlayerController] 本回合非单张牌型已使用过一次")
			return false
		non_single_used_this_turn = true

	# Demo 0.3：按“牌型 -> 技能 -> 效果”链路统一结算
	var resolve_context = {
		"source": "player_skill",
		"player_controller": self,
		"deck_manager": deck_manager,
	}
	for key in target_context.keys():
		resolve_context[key] = target_context[key]

	# 钩子3（主动型JQK）：单张且为主动型牌时，二选一（普通技能 vs 特殊技能）
	if pattern_type == PatternTypes.Type.SINGLE:
		var active_card := cards[0] as CardData
		if active_card and active_card.special and active_card.special.has_active():
			var used_special: bool = await _resolve_active_card(active_card, resolve_context)
			if used_special:
				for c in cards:
					play_card(c)
				print("[PlayerController] 主动型牌使用特殊技能: %s" % active_card.get_short_text())
				return true

	skill_resolver.resolve_played_cards(cards, pattern_type, resolve_context)

	for c in cards:
		play_card(c)

	print("[PlayerController] 已打出 %d 张，牌型=%s" % [cards.size(), PatternTypes.to_text(pattern_type)])
	return true


## 钩子3（主动型）：弹 ChoiceService 二选一，返回是否使用了特殊技能
func _resolve_active_card(card: CardData, resolve_context: Dictionary) -> bool:
	var sp: CardSpecialData = card.special
	var request := {
		"title": sp.active_choice_title,
		"prompt": card.get_short_text(),
		"mode": "single", "min": 1, "max": 1, "cancelable": false,
		"options": [
			{"id": "special", "label": sp.active_label, "enabled": true, "payload": null},
			{"id": "normal", "label": sp.normal_label, "enabled": true, "payload": null},
		],
	}
	var result: Dictionary = await ChoiceService.request_choice(request)
	var ids: Array = result.get("ids", [])
	if ids.is_empty() or str(ids[0]) != "special":
		return false

	# 使用特殊技能：把 active_sequence 压入效果栈结算
	var stack: EffectStack = skill_resolver.effect_stack
	var effects: Array = sp.active_sequence.create_effects()
	var ctx := resolve_context.duplicate()
	ctx["targets"] = _resolve_active_targets(card, resolve_context)
	ctx["source_node"] = self
	for i in range(effects.size() - 1, -1, -1):
		stack.push(effects[i], ctx)
	stack.resolve_all()
	return true


func _resolve_active_targets(_card: CardData, context: Dictionary) -> Array:
	# 主动型牌目标：默认取 enemy_target（单体）或玩家自身
	if context.has("enemy_target") and context.get("enemy_target") != null:
		return [context.get("enemy_target")]
	return [self]


func _on_discard_cards_requested(cards: Array) -> void:
	if current_phase != Phase.PlayerPhase.DISCARD:
		print("[PlayerController] 当前不在弃牌阶段")
		return

	if cards.is_empty():
		return

	for c in cards:
		if c in hand_manager.get_cards():
			hand_manager.remove_card(c)
			deck_manager.discard_card(c, "discard_phase")

	var hand_count := hand_manager.get_card_count()
	print("[PlayerController] 弃牌后手牌=%d, 上限=%d" % [hand_count, max_hand_size])
	if hand_count <= max_hand_size:
		print("[PlayerController] 弃牌完成，自动结束回合")
		Events.phase_advance_requested.emit()


func _has_required_target(skill_data: Skill, target_context: Dictionary) -> bool:
	var target_type := skill_data.get_target_type_key()
	match target_type:
		"single_enemy":
			return target_context.get("enemy_target") != null
		_:
			return true


func get_effect_stack() -> EffectStack:
	return skill_resolver.effect_stack
