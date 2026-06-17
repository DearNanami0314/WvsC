class_name DamageChoiceEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 受伤选择效果 (Demo 0.7)
# 职责：玩家受伤时的三选一入口，压入对应的子 Effect
# params: {"amount": N}
# 三选一优先顺序（默认策略，无UI时）：
#   1. 手牌弃置 (DiscardEffect)
#   2. 就绪堆顶弃 (DiscardFromDrawEffect)
#   3. 弃牌堆销毁 (DestroyFromDiscardEffect)
# 未来UI弹窗通过 damage_choice_requested 信号介入
# =========================================================

const DiscardScript := preload("res://Core/Effects/discard_effect.gd")
const DrawDiscardScript := preload("res://Core/Effects/discard_from_draw_effect.gd")
const DestroyScript := preload("res://Core/Effects/destroy_from_discard_effect.gd")


func execute(context: Dictionary) -> void:
	var amount: int = int(params.get("amount", 0))
	if amount <= 0:
		return

	var hand_manager: Node = context.get("hand_manager") as Node
	var deck_manager: Node = context.get("deck_manager") as Node
	var effect_stack: EffectStack = context.get("effect_stack") as EffectStack
	var source: String = str(context.get("source", "damage"))

	if deck_manager == null or effect_stack == null:
		_append_log("受伤选择跳过：缺少 deck_manager 或 effect_stack")
		return

	# 统计各堆可用数量
	var available_hand := 0
	if hand_manager and hand_manager.has_method("get_card_count"):
		available_hand = hand_manager.get_card_count()

	var available_draw: int = deck_manager.draw_pile.size()
	var available_discard: int = deck_manager.discard_pile.size()

	# 死亡判定：三堆都不够
	var total: int = available_hand + available_draw + available_discard
	if total < amount:
		_append_log("牌库枯竭: 手牌=%d, 就绪=%d, 弃牌=%d, 伤害=%d → 死亡" % [available_hand, available_draw, available_discard, amount])
		_emit_player_died()
		return

	# 发射信号（留给未来 UI 弹窗）
	_emit_choice_signal(amount, available_hand, available_draw, available_discard)

	# 精确预算分配：手牌 → 就绪堆 → 弃牌堆销毁
	var from_hand: int = mini(amount, available_hand)
	var remaining := amount - from_hand
	var from_draw: int = mini(remaining, available_draw)
	remaining -= from_draw
	var from_discard: int = remaining  # 剩下的从弃牌堆销毁

	var choice_context := context.duplicate()

	_push_hand_discard(from_hand, hand_manager, choice_context, effect_stack, source)
	_push_draw_discard(from_draw, choice_context, effect_stack)
	_push_destroy(from_discard, choice_context, effect_stack)

	_append_log("受伤选择: 总量=%d 手=%d 就绪=%d 销毁=%d" % [amount, from_hand, from_draw, from_discard])


func _push_hand_discard(count: int, hand_manager, ctx: Dictionary, stack: EffectStack, source: String) -> void:
	if count <= 0:
		return

	for _i in range(count):
		var e: BaseEffect = DiscardScript.new()
		e.setup({"amount": 1, "source": "damage:" + source})
		stack.push(e, ctx)

	_append_log("  手牌弃置: %d 张" % count)


func _push_draw_discard(count: int, ctx: Dictionary, stack: EffectStack) -> void:
	if count <= 0:
		return

	var e: BaseEffect = DrawDiscardScript.new()
	e.setup({"amount": count})
	stack.push(e, ctx)

	_append_log("  就绪堆弃: %d 张" % count)


func _push_destroy(count: int, ctx: Dictionary, stack: EffectStack) -> void:
	if count <= 0:
		return

	var e: BaseEffect = DestroyScript.new()
	e.setup({"amount": count})
	stack.push(e, ctx)

	_append_log("  弃牌堆销毁: %d 张" % count)


func _emit_choice_signal(amount: int, hand: int, draw: int, discard: int) -> void:
	var options := {"hand": hand, "draw": draw, "discard": discard}
	var events := _get_events_bus()
	if events and events.has_signal("damage_choice_requested"):
		events.damage_choice_requested.emit(amount, options)


func _emit_player_died() -> void:
	var events := _get_events_bus()
	if events:
		events.append_battle_log("玩家牌库枯竭，战斗失败")
		if events.has_signal("player_died"):
			events.player_died.emit()