class_name ExplorationManager
extends Node2D

# =========================================================
# 探索管理器 (Demo 1.0)
# 职责：探索场景的根节点 + 状态机
#   - 加载当前节点 → 按类型分发到对应 handler
#   - 管理节点间流程推进（线性顺序链接）
#   - 与 RunManager 协作处理场景切换
#
# 状态机：
#   IDLE → IN_NARRATIVE → (玩家点击继续) → 推进 → IN_NARRATIVE / COMPLETE
#   (P2: → IN_BATTLE → 场景切换 → 战斗结束返回 → 推进)
#   (P3: → IN_CHOICE → 玩家选择 → 推进)
#   (P4: → IN_SHOP → 玩家离开 → 推进)
# =========================================================

# -------------------------
# 状态枚举
# -------------------------
enum State {
	IDLE,
	IN_NARRATIVE,
	IN_CHOICE,
	IN_BATTLE,
	IN_SHOP,
	COMPLETE,
}

# -------------------------
# @onready 节点引用
# -------------------------
@onready var narrative_panel: NarrativePanel = $NarrativePanel
@onready var choice_panel: ChoicePanel = $ChoicePanel
@onready var shop_panel: ShopPanel = $ShopPanel
@onready var settlement_panel: SettlementPanel = $SettlementPanel
@onready var background_rect: TextureRect = $BackgroundLayer/Background

# -------------------------
# 运行时变量
# -------------------------
var state: State = State.IDLE
var current_node: ExploreNodeBase = null


# =========================================================
# 生命周期
# =========================================================

func _ready() -> void:
	# 连接信号
	Events.narrative_continue_requested.connect(_on_narrative_continue)
	Events.event_choice_selected.connect(_on_choice_selected)
	Events.shop_closed.connect(_on_shop_closed)
	Events.run_completed.connect(_on_run_completed)

	# 检查是否有活跃的周目
	if RunManager.run_state == null:
		Log.d("[ExplorationManager] 无活跃周目，等待 RunManager.start_new_run()")
		return

	# 检查是否从战斗返回
	if not RunManager.get_last_battle_result().is_empty():
		# 恢复当前节点（从 RunManager 的 pending battle node）
		current_node = RunManager.get_pending_battle_node()
		_on_battle_returned(RunManager.get_last_battle_result())
		RunManager.clear_pending_battle()
	else:
		# 新周目开始，进入起始节点
		_enter_current_node()


# =========================================================
# 节点进入
# =========================================================

func _enter_current_node() -> void:
	if RunManager.run_state == null:
		push_error("[ExplorationManager] run_state 为空")
		return

	if not RunManager.run_state.has_current_node():
		# current_node_id 为空 = 周目结束
		Events.run_completed.emit()
		return

	current_node = RunManager.run_state.get_current_node()
	if current_node == null:
		push_error("[ExplorationManager] 未找到节点: %s" % RunManager.run_state.current_node_id)
		Events.run_completed.emit()
		return

	# 检查进入条件
	if not current_node.can_enter(RunManager.character_stats):
		push_warning("[ExplorationManager] 不满足节点进入条件: %s" % current_node.id)
		# 跳过此节点，尝试下一个
		_advance_to(current_node.next_node_id)
		return

	Log.d("[ExplorationManager] 进入节点: %s (%s)" % [current_node.id, current_node.display_name])
	Events.node_entered.emit(current_node.id)

	# 设置背景图
	if current_node.background:
		background_rect.texture = current_node.background
		background_rect.visible = true
	else:
		background_rect.visible = false

	# 执行进入效果
	if current_node.has_enter_effect():
		current_node.on_enter_effect.apply(RunManager.character_stats)
		Log.d("[ExplorationManager] 已执行进入效果")

	# 设置完成标记
	for flag in current_node.completion_flags:
		RunManager.character_stats.add_flag(flag)

	# 按类型分发
	if current_node is NarrativeNode:
		_enter_narrative(current_node as NarrativeNode)
	elif current_node is ChoiceNode:
		_enter_choice(current_node as ChoiceNode)
	elif current_node is BattleNode:
		_enter_battle(current_node as BattleNode)
	elif current_node is ShopNode:
		_enter_shop(current_node as ShopNode)
	elif current_node is SettlementNode:
		_enter_settlement(current_node as SettlementNode)
	else:
		push_warning("[ExplorationManager] 未知节点类型，跳过: %s" % current_node.get_class())
		_advance_to(current_node.next_node_id)


# =========================================================
# NarrativeNode 处理
# =========================================================

func _enter_narrative(node: NarrativeNode) -> void:
	state = State.IN_NARRATIVE
	Events.narrative_displayed.emit(node.narrative_text, node.display_name, node.speaker)


func _on_narrative_continue() -> void:
	if state != State.IN_NARRATIVE:
		return
	if current_node == null:
		return
	_advance_to(current_node.next_node_id)


# =========================================================
# ChoiceNode 处理 (P3 实现)
# =========================================================

func _enter_choice(node: ChoiceNode) -> void:
	state = State.IN_CHOICE
	choice_panel.show_choices(node)


func _on_choice_selected(index: int) -> void:
	if state != State.IN_CHOICE:
		return
	if current_node == null or not (current_node is ChoiceNode):
		return
	var node := current_node as ChoiceNode
	if index < 0 or index >= node.options.size():
		return

	var option := node.options[index]

	# 检查条件（双保险，ChoicePanel 已做一层）
	if option.condition and not option.condition.is_met(RunManager.character_stats):
		Log.d("[ExplorationManager] 选项条件不满足: %s" % option.label)
		return

	# 执行效果
	if option.effect:
		option.effect.apply(RunManager.character_stats)
		Log.d("[ExplorationManager] 已执行选项效果: %s" % option.label)

	# 设置标记
	for flag in option.sets_flags:
		RunManager.character_stats.add_flag(flag)

	# 跳转（选项的 next_node_id 优先，空则用节点的默认 next_node_id）
	var next_id := option.next_node_id if not option.next_node_id.is_empty() else node.next_node_id
	_advance_to(next_id)


# =========================================================
# BattleNode 处理 (P2 实现)
# =========================================================

func _enter_battle(node: BattleNode) -> void:
	state = State.IN_BATTLE
	Log.d("[ExplorationManager] 进入战斗: %s → %s" % [
		node.id, node.battle_config.battle_id if node.battle_config else "?"
	])
	RunManager.start_battle(node)


## 从战斗返回（exploration.tscn 重新加载时由 _ready 调用）
func _on_battle_returned(result: String) -> void:
	Log.d("[ExplorationManager] 战斗返回: %s" % result)
	if current_node is BattleNode:
		var node := current_node as BattleNode
		if result == "Victorious!":
			_advance_to(node.victory_next_node)
		else:
			if node.defeat_next_node.is_empty():
				Events.run_failed.emit()
			else:
				_advance_to(node.defeat_next_node)
	else:
		# 非战斗节点但收到了战斗返回信号，异常情况
		push_warning("[ExplorationManager] 收到战斗返回但当前节点非 BattleNode")
		_enter_current_node()


# =========================================================
# ShopNode 处理 (P4 实现)
# =========================================================

func _enter_shop(node: ShopNode) -> void:
	state = State.IN_SHOP
	shop_panel.show_shop(node)


func _on_shop_closed() -> void:
	if state != State.IN_SHOP:
		return
	if current_node == null:
		return
	_advance_to(current_node.next_node_id)


# =========================================================
# SettlementNode 处理 (P4)
# =========================================================

func _enter_settlement(node: SettlementNode) -> void:
	state = State.COMPLETE
	settlement_panel.show_settlement(node)


# =========================================================
# 流程推进
# =========================================================

func _advance_to(node_id: String) -> void:
	# 执行离开效果
	if current_node != null and current_node.has_exit_effect():
		current_node.on_exit_effect.apply(RunManager.character_stats)
		Log.d("[ExplorationManager] 已执行离开效果")

	# 推进到下一节点
	RunManager.run_state.advance_to(node_id)

	# 进入新节点
	_enter_current_node()


# =========================================================
# 信号回调
# =========================================================

func _on_run_completed() -> void:
	state = State.COMPLETE
	Log.d("[ExplorationManager] ====== 周目完成 ======")
	# TODO: 显示结算/返回主菜单
	# 暂时直接结束周目
	RunManager.end_run()
