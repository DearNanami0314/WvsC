extends Node

# =========================================================
# 战斗 API 委托层 (Demo 0.8, Autoload 单例名: BattleAPI)
# 职责：效果不直接修改世界状态，全部通过 BattleAPI 委托
#       通过 target_node 查找 LifeComponent / BlockComponent 执行操作
# 注意：不使用 class_name，避免与 autoload 单例名冲突
# =========================================================

# -------------------------
# 运行时变量
# -------------------------
var _player_controller: Node
var _deck_manager: Node


# =========================================================
# 依赖注入
# =========================================================

func register_player_controller(pc: Node) -> void:
	_player_controller = pc

func register_deck_manager(dm: Node) -> void:
	_deck_manager = dm


# =========================================================
# 公开接口 — 伤害
# =========================================================

## target_node: 目标实体节点（其下应有 LifeComponent / BlockComponent 子节点）
func deal_damage(source: String, target_node: Node, amount: int, damage_type: String = "physical") -> int:
	var remaining := maxi(amount, 0)
	if remaining <= 0 or target_node == null:
		return 0

	# 1. 护甲吸收
	var block: BlockComponent = _find_component(target_node, "BlockComponent") as BlockComponent
	if block and block.has_block():
		remaining = block.absorb_damage(remaining)

	if remaining <= 0:
		_emit_damage_signal(source, target_node, amount, amount)
		return amount

	# 2. 生命伤害
	var life: LifeComponent = _find_component(target_node, "LifeComponent") as LifeComponent
	if life:
		life.take_damage(remaining, source)

	# 3. 信号
	_emit_damage_signal(source, target_node, amount, remaining)
	return remaining


# =========================================================
# 公开接口 — 玩家受伤（交互式三选一）
# =========================================================

## 玩家受伤的异步入口：护甲吸收 → 算选项 → 死亡判定 → 弹窗等待选择 → 结算
## 调用方（EnemyController 等）需 await 此方法，确保选择+结算完成后再继续回合
## choice 规则（选项1）：整额单选，目标堆需 ≥remaining 张才可选；无单堆可承受 → 死亡
func player_take_damage_async(source: String, amount: int) -> int:
	var remaining := maxi(amount, 0)
	var player: Node = _player_controller
	if remaining <= 0 or player == null:
		return 0

	# 1. 护甲吸收（同步，先于选择）
	var block: BlockComponent = _find_component(player, "BlockComponent") as BlockComponent
	if block and block.has_block():
		remaining = block.absorb_damage(remaining)
	if remaining <= 0:
		_emit_damage_signal(source, player, amount, amount)
		return amount

	# 2. 统计各堆可用数量
	var hand_manager: Node = player.get("hand_manager") as Node
	var deck_manager: Node = player.get("deck_manager") as Node
	var available_hand := 0
	if hand_manager and hand_manager.has_method("get_card_count"):
		available_hand = hand_manager.get_card_count()
	var available_draw: int = deck_manager.draw_pile.size() if deck_manager else 0
	var available_discard: int = deck_manager.discard_pile.size() if deck_manager else 0

	# 3. 死亡判定（选项1：无单堆可承受 remaining → 死亡）
	var can_hand := available_hand >= remaining
	var can_draw := available_draw >= remaining
	var can_discard := available_discard >= remaining
	if not (can_hand or can_draw or can_discard):
		_append_log("无单堆可承受 %d 点伤害 (手=%d 就绪=%d 弃=%d) → 死亡" % [remaining, available_hand, available_draw, available_discard])
		_emit_damage_signal(source, player, amount, remaining)
		_emit_player_died()
		return remaining

	# 4. 发请求信号 → 等待玩家选择
	var options := {
		"amount": remaining,
		"hand": available_hand, "hand_enabled": can_hand,
		"draw": available_draw, "draw_enabled": can_draw,
		"discard": available_discard, "discard_enabled": can_discard,
	}
	var events := _get_events()
	if events == null:
		return remaining

	events.damage_choice_requested.emit(remaining, options)
	var choice: String = await events.damage_choice_selected

	# 5. 按选择结算（走效果栈）
	_apply_damage_choice(choice, remaining, source, player, hand_manager, deck_manager)
	_emit_damage_signal(source, player, amount, remaining)
	return remaining


## 根据玩家选择压入对应 Effect 并同步结算
func _apply_damage_choice(choice: String, count: int, source: String, player: Node, hand_manager: Node, deck_manager: Node) -> void:
	var stack: EffectStack = null
	if player.has_method("get_effect_stack"):
		stack = player.get_effect_stack()
	if stack == null:
		_append_log("受伤结算跳过：无 effect_stack")
		return

	var ctx := {
		"hand_manager": hand_manager,
		"deck_manager": deck_manager,
		"effect_stack": stack,
		"source": source,
	}

	match choice:
		"draw":
			var e = load("res://Core/Effects/discard_from_draw_effect.gd").new()
			e.setup({"amount": count})
			stack.push(e, ctx)
		"discard":
			var e = load("res://Core/Effects/destroy_from_discard_effect.gd").new()
			e.setup({"amount": count})
			stack.push(e, ctx)
		_:  # "hand" 默认
			for _i in range(count):
				var e = load("res://Core/Effects/discard_effect.gd").new()
				e.setup({"amount": 1, "source": "damage:" + source})
				stack.push(e, ctx)

	stack.resolve_all()
	_append_log("受伤结算: choice=%s, count=%d" % [choice, count])


func _emit_player_died() -> void:
	var events := _get_events()
	if events:
		events.append_battle_log("玩家牌库枯竭，战斗失败")
		if events.has_signal("player_died"):
			events.player_died.emit()


# =========================================================
# 公开接口 — 治疗
# =========================================================

func heal(amount: int, context: Dictionary = {}) -> int:
	var requested := maxi(amount, 0)
	if requested <= 0:
		return 0

	var deck_manager: Node = context.get("deck_manager") as Node
	if deck_manager == null:
		deck_manager = _deck_manager
	if deck_manager == null:
		_append_log("[BattleAPI] 治疗跳过：缺少 deck_manager")
		return 0

	var moved := 0
	while moved < requested and not deck_manager.discard_pile.is_empty():
		var card = deck_manager.discard_pile.pop_back()
		deck_manager.draw_pile.append(card)
		moved += 1

	if deck_manager.has_method("_update_deck_count"):
		deck_manager._update_deck_count()

	var events_bus: Node = _get_events()
	if events_bus != null and events_bus.has_signal("heal_applied"):
		events_bus.heal_applied.emit(requested, moved)
	_append_log("[BattleAPI] 治疗结算: requested=%d, actual=%d" % [requested, moved])
	return moved


# =========================================================
# 公开接口 — 护甲
# =========================================================

func add_block(target_node: Node, amount: int) -> int:
	var final_amount := maxi(amount, 0)
	if final_amount <= 0 or target_node == null:
		return 0

	var block: BlockComponent = _find_component(target_node, "BlockComponent") as BlockComponent
	if block:
		block.add_block(final_amount)

	var events_bus: Node = _get_events()
	if events_bus != null and events_bus.has_signal("block_added"):
		events_bus.block_added.emit(target_node.name, final_amount)
	return final_amount


func strip_block(target_node: Node, amount: int) -> int:
	var final_amount := maxi(amount, 0)
	if final_amount <= 0 or target_node == null:
		return 0

	var block: BlockComponent = _find_component(target_node, "BlockComponent") as BlockComponent
	var stripped := 0
	if block:
		stripped = block.strip_block(final_amount)

	var events_bus: Node = _get_events()
	if events_bus != null and events_bus.has_signal("block_stripped"):
		events_bus.block_stripped.emit(target_node.name, stripped)
	return stripped


# =========================================================
# 公开接口 — 抽牌
# =========================================================

func draw_cards(count: int, context: Dictionary = {}) -> int:
	var final_count := maxi(count, 0)
	if final_count <= 0:
		return 0

	var player_controller: Node = context.get("player_controller") as Node
	if player_controller == null:
		player_controller = _player_controller
	if player_controller != null and player_controller.has_method("draw_cards"):
		player_controller.draw_cards(final_count)
		return final_count

	_append_log("[BattleAPI] 抽牌跳过：缺少 player_controller")
	return 0


# =========================================================
# 内部实现
# =========================================================

func _find_component(parent: Node, node_name: String) -> Node:
	if parent == null:
		return null
	return parent.get_node_or_null(node_name)


func _emit_damage_signal(source: String, target_node: Node, amount: int, final_amount: int) -> void:
	var events_bus: Node = _get_events()
	if events_bus == null:
		return
	if events_bus.has_signal("damage_dealt"):
		events_bus.damage_dealt.emit(source, target_node.name, amount, final_amount)


func _get_events() -> Node:
	var main_loop := Engine.get_main_loop()
	if main_loop == null:
		return null
	var root: Node = main_loop.get("root") as Node
	if root == null:
		return null
	if root.has_node("Events"):
		return root.get_node("Events")
	return null


func _append_log(message: String) -> void:
	var events_bus: Node = _get_events()
	if events_bus != null and events_bus.has_method("append_battle_log"):
		events_bus.append_battle_log(message)
