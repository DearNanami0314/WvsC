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

## 临时的受伤结算停顿（无动画版）：弹出 -N 后等待该秒数再继续下一次伤害
const PLAYER_DAMAGE_FEEDBACK_DELAY := 0.45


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
## damage_type: slash/pierce/blunt(物理攻击) / burn/freeze/poison(DoT) / force/psychic/radiant/necrotic
func deal_damage(source: String, target_node: Node, amount: int, damage_type: String = DamageTypes.SLASH) -> int:
	var remaining := maxi(amount, 0)
	Log.d("[DBG-BattleAPI] deal_damage: source=%s target=%s amount=%d type=%s" % [source, target_node.name if target_node else "null", remaining, damage_type])
	if remaining <= 0 or target_node == null:
		return 0

	# 0. 闪避检查（神圣之盾/庇护）：优先于护甲结算
	var tgt_sc := _find_component(target_node, "StatusComponent")
	if tgt_sc and tgt_sc.has_method("get_status_stacks"):
		if tgt_sc.get_status_stacks("divine_shield") > 0:
			# 闪避：消耗一层，完全免疫本次伤害
			var status = tgt_sc.get_statuses()
			for st in status:
				if st.data.id == "divine_shield":
					st.current_stacks -= 1
					if st.current_stacks <= 0:
						tgt_sc.remove_status(st)
					else:
						tgt_sc.statuses_changed.emit()
					break
			Log.d("[BattleAPI] 闪避触发：完全免疫 %d 点伤害" % remaining)
			Events.append_battle_log("闪避！免疫 %d 点伤害" % remaining, "DAMAGE")
			_emit_damage_signal(source, target_node, amount, 0, damage_type)
			return 0

	# 0.5. 护甲吸收前的同步窗口（腐蚀等词条）
	# 目标词条减伤（厚皮等），在护甲与伤害信号之前生效
	remaining = _apply_trait_damage_reduction(target_node, remaining, damage_type)
	if remaining <= 0:
		_emit_damage_signal(source, target_node, amount, 0, damage_type)
		return 0
	_emit_damage_incoming(source, target_node, remaining, damage_type)

	# 1. 护甲吸收
	var block: BlockComponent = _find_component(target_node, "BlockComponent") as BlockComponent
	if block and block.has_block():
		remaining = block.absorb_damage(remaining)

	if remaining <= 0:
		# 完全被护盾吸收：final_amount 记 0，供战斗记录判定“是否被格挡”
		_emit_damage_signal(source, target_node, amount, 0, damage_type)
		return amount

	# 2. 生命伤害
	var life: LifeComponent = _find_component(target_node, "LifeComponent") as LifeComponent
	if life:
		life.take_damage(remaining, source)

	# 3. 信号
	_emit_damage_signal(source, target_node, amount, remaining, damage_type)
	return remaining


## 无视护甲的伤害（力场伤害、中毒等）
func deal_damage_ignore_block(source: String, target_node: Node, amount: int, damage_type: String = "force") -> int:
	var remaining := maxi(amount, 0)
	if remaining <= 0 or target_node == null:
		return 0
	# 目标词条减伤（厚皮等），无视护甲时同样生效
	remaining = _apply_trait_damage_reduction(target_node, remaining, damage_type)
	if remaining <= 0:
		_emit_damage_signal(source, target_node, amount, 0, damage_type)
		return 0

	# 0. 闪避检查（神圣之盾/庇护）：优先于一切
	var tgt_sc := _find_component(target_node, "StatusComponent")
	if tgt_sc and tgt_sc.has_method("get_status_stacks"):
		if tgt_sc.get_status_stacks("divine_shield") > 0:
			var status = tgt_sc.get_statuses()
			for st in status:
				if st.data.id == "divine_shield":
					st.current_stacks -= 1
					if st.current_stacks <= 0:
						tgt_sc.remove_status(st)
					else:
						tgt_sc.statuses_changed.emit()
					break
			Log.d("[BattleAPI] 闪避触发：完全免疫 %d 点伤害" % remaining)
			Events.append_battle_log("闪避！免疫 %d 点伤害" % remaining, "DAMAGE")
			_emit_damage_signal(source, target_node, amount, 0, damage_type)
			return 0

	# 跳过护甲，直接扣生命
	var life: LifeComponent = _find_component(target_node, "LifeComponent") as LifeComponent
	if life:
		life.take_damage(remaining, source)

	_emit_damage_signal(source, target_node, amount, remaining, damage_type)
	return remaining


## 即死 / 斩杀（供 ExecuteEffect 使用）：无视护甲与闪避，直接扣除目标全部当前生命
## 与 deal_damage 系列不同：不检查 divine_shield、不经过 BlockComponent
## 返回实际扣除的生命值（0 = 无有效目标/已死）
func instant_kill(source: String, target_node: Node) -> int:
	if target_node == null:
		return 0
	var life: LifeComponent = _find_component(target_node, "LifeComponent") as LifeComponent
	if life == null or life.is_dead():
		return 0
	var hp := life.current_hp
	if hp <= 0:
		return 0
	life.take_damage(hp, source)
	_emit_damage_signal(source, target_node, hp, hp, "execute")
	Log.d("[BattleAPI] 即死：%s 被斩杀（无视护甲与闪避）" % target_node.name)
	return hp


# =========================================================
# 公开接口 — 玩家受伤（委托给 HandCardComponent）
# =========================================================

## 玩家受伤的异步入口：护甲吸收（同步）后委托 HandCardComponent 处理选择+结算
## 调用方（EnemyController 等）需 await 此方法
func player_take_damage_async(source: String, amount: int, damage_type: String = DamageTypes.SLASH) -> int:
	var remaining := maxi(amount, 0)
	var player: Node = _player_controller
	if remaining <= 0 or player == null:
		return 0

	# 0. 弱点 / 抗力 / 免疫（在护甲之前结算）
	damage_type = DamageTypes.normalize(damage_type)
	var tgt_sc := _find_component(player, "StatusComponent")
	if tgt_sc and tgt_sc.has_method("modify_incoming_damage"):
		remaining = tgt_sc.modify_incoming_damage(remaining, damage_type)
	if remaining <= 0:
		_emit_damage_signal(source, player, amount, 0, damage_type)
		return 0

	# 0.5. 护甲吸收前的同步窗口（腐蚀等词条）
	_emit_damage_incoming(source, player, remaining, damage_type)

	# 1. 护甲吸收（同步，玩家可选）
	var block: BlockComponent = _find_component(player, "BlockComponent") as BlockComponent
	if block and block.has_block():
		remaining = block.absorb_damage(remaining)
	if remaining <= 0:
		# 完全被护盾吸收：final_amount 记 0，供战斗记录判定“是否被格挡”
		_emit_damage_signal(source, player, amount, 0, damage_type)
		return amount

	# 2. 委托 HandCardComponent 处理：算选项 → 选择 → 结算 → 死亡判定
	var hand_card: Node = _find_component(player, "HandCardComponent")
	if hand_card and hand_card.has_method("absorb_damage_async"):
		await hand_card.absorb_damage_async(source, remaining)
	else:
		push_warning("[BattleAPI] 未找到 HandCardComponent，伤害未结算")

	if _play_player_damage_feedback(remaining) and player.is_inside_tree():
		await player.get_tree().create_timer(PLAYER_DAMAGE_FEEDBACK_DELAY).timeout

	_emit_damage_signal(source, player, amount, remaining, damage_type)
	return remaining


## 临时反馈：在玩家头顶显示 -N 并上飘淡出；只在真实战斗场景生效
func _play_player_damage_feedback(amount: int) -> bool:
	if amount <= 0:
		return false
	var player: Node = _player_controller
	if player == null or not is_instance_valid(player) or not player.is_inside_tree():
		return false
	var battle_root := player.get_parent()
	if battle_root == null:
		return false
	var character: Node = battle_root.get_node_or_null("BattlefieldLayer/PlayerCharacter")
	if character == null:
		return false
	var label := Label.new()
	label.text = "-%d" % amount
	label.position = Vector2(-80, -180)
	label.custom_minimum_size = Vector2(160, 60)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.z_index = 120
	label.add_theme_font_size_override("font_size", 48)
	label.add_theme_color_override("font_color", Color(1.0, 0.3, 0.25, 1.0))
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 1.0))
	label.add_theme_constant_override("outline_size", 8)
	character.add_child(label)
	var tween := label.create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - 55.0, PLAYER_DAMAGE_FEEDBACK_DELAY)
	tween.tween_property(label, "modulate:a", 0.0, PLAYER_DAMAGE_FEEDBACK_DELAY)
	tween.chain().tween_callback(label.queue_free)
	return true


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

	# 从弃牌堆最底部（最早进入的牌）取 X 张
	var moved := 0
	var picked_cards: Array = []
	while moved < requested and not deck_manager.discard_pile.is_empty():
		# pop_front = 取最底部（最早进入弃牌堆的牌）
		var card = deck_manager.discard_pile.pop_front()
		picked_cards.append(card)
		moved += 1

	# 洗混取出的牌
	if picked_cards.size() > 1:
		RunManager.shuffle_array(picked_cards)

	# 放入就绪牌堆底部
	for card in picked_cards:
		deck_manager.draw_pile.append(card)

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

func _apply_trait_damage_reduction(target_node: Node, amount: int, damage_type: String) -> int:
	var traits = _find_component(target_node, "EnemyTraitComponent")
	if traits != null and traits.has_method("modify_incoming_damage"):
		return traits.modify_incoming_damage(amount, damage_type)
	return amount


func _find_component(parent: Node, node_name: String) -> Node:
	if parent == null:
		return null
	var comp = parent.get_node_or_null(node_name)
	if comp != null:
		return comp
	# 组件不在target上 → 查父节点（如 EnemyUI → Enemy_0）
	var grandparent = parent.get_parent()
	if grandparent != null:
		return grandparent.get_node_or_null(node_name)
	return null


func _emit_damage_signal(source: String, target_node: Node, amount: int, final_amount: int, damage_type: String = DamageTypes.SLASH) -> void:
	var events_bus: Node = _get_events()
	if events_bus == null:
		return
	if events_bus.has_signal("damage_dealt"):
		events_bus.damage_dealt.emit(source, target_node.name, amount, final_amount, damage_type)


## 护甲吸收前的同步广播（词条：腐蚀）
func _emit_damage_incoming(source: String, target_node: Node, amount: int, damage_type: String) -> void:
	var events_bus: Node = _get_events()
	if events_bus == null or target_node == null:
		return
	if events_bus.has_signal("damage_incoming"):
		events_bus.damage_incoming.emit(source, target_node, amount, damage_type)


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


func _append_log(message: String, category: String = "DAMAGE") -> void:
	var events_bus: Node = _get_events()
	if events_bus != null and events_bus.has_method("append_battle_log"):
		events_bus.append_battle_log(message, category)
