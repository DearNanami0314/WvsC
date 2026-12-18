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
	IN_CHECK,
	COMPLETE,
	AWAITING_TAROT_REVEAL,   # v2 新增: 等玩家翻牌
}

# -------------------------
# @onready 节点引用
# -------------------------
@onready var narrative_panel: NarrativePanel = $NarrativePanel
@onready var choice_panel: ChoicePanel = $ChoicePanel
@onready var shop_panel: ShopPanel = $ShopPanel
@onready var settlement_panel: SettlementPanel = $SettlementPanel
@onready var card_check_panel = $CardCheckPanel
@onready var background_rect: TextureRect = $BackgroundLayer/Background
@onready var tarot_draw_layer: TarotDrawController = $TarotDrawLayer

const CARD_CHECK_EVALUATOR := preload("res://Core/Check/card_check_evaluator.gd")

# -------------------------
# 运行时变量
# -------------------------
var state: State = State.IDLE
var current_node: ExploreNodeBase = null


# =========================================================
# 生命周期
# =========================================================

func _ready() -> void:
	Log.d("[ExplorationManager] ====== _ready 入口 ======")
	# 连接信号
	Events.narrative_continue_requested.connect(_on_narrative_continue)
	Events.event_choice_selected.connect(_on_choice_selected)
	Events.shop_closed.connect(_on_shop_closed)
	Events.run_completed.connect(_on_run_completed)
	Events.run_failed.connect(_on_run_failed)
	settlement_panel.settlement_continue_requested.connect(_on_settlement_continue)
	card_check_panel.check_finished.connect(_on_card_check_finished)
	# v3 (Demo 1.4): 抽牌视图 —— 节点牌选中后进入节点
	Events.tarot_node_selected.connect(_on_tarot_node_selected)

	# 检查是否有活跃的周目
	if RunManager.run_state == null:
		Log.d("[ExplorationManager] 无活跃周目，等待 RunManager.start_new_run()")
		return

	Log.d("[ExplorationManager] run_state 存在: phase=%d current_node_id=%s" % [
		RunManager.run_state.run_phase, RunManager.run_state.current_node_id
	])
	Log.d("[ExplorationManager] _last_battle_result=%s" % RunManager.get_last_battle_result())

	# 检查是否从战斗返回
	if not RunManager.get_last_battle_result().is_empty():
		Log.d("[ExplorationManager] 检测到战斗返回，调用 _on_battle_returned")
		# 恢复当前节点（从 RunManager 的 pending battle node）
		current_node = RunManager.get_pending_battle_node()
		Log.d("[ExplorationManager] pending battle node=%s" % str(current_node))
		await _on_battle_returned(RunManager.get_last_battle_result())
		RunManager.clear_pending_battle()
		Log.d("[ExplorationManager] pending battle 已清除")
	else:
		# v2: 基于 run_phase 决定入口
		_enter_current_phase()


# =========================================================
# v2: 基于 run_phase 决定何时翻牌或进入节点
# =========================================================

func _enter_current_phase() -> void:
	if RunManager.run_state == null:
		return
	match RunManager.run_state.run_phase:
		RunState.RunPhase.AWAITING_TAROT_REVEAL:
			# Demo 1.4: 抽牌视图接管
			var ts = RunManager.run_state.tarot_state
			if ts != null and not ts.has_choices_available() and ts.get_choices().is_empty():
				# 无牌可抽 → 关结束
				Log.d("[ExplorationManager] 无可抽牌 → $stage_end")
				RunManager.run_state.advance_to("$stage_end")
				_enter_current_phase()
				return
			state = State.AWAITING_TAROT_REVEAL
			Log.d("[ExplorationManager] 显示抽牌视图, 等待玩家抽牌 (state=AWAITING_TAROT_REVEAL)")
			if tarot_draw_layer != null:
				tarot_draw_layer.enter_idle()
		RunState.RunPhase.IN_NODE:
			if tarot_draw_layer != null:
				tarot_draw_layer.hide_view()
			_enter_current_node()
		RunState.RunPhase.COMPLETE:
			Events.run_completed.emit()
		RunState.RunPhase.STAGE_TRANSITION:
			# 读档可能落在瞬间态：有塔罗状态则回到抽牌，否则结束周目
			if RunManager.run_state.tarot_state != null:
				RunManager.run_state.run_phase = RunState.RunPhase.AWAITING_TAROT_REVEAL
			else:
				RunManager.run_state.run_phase = RunState.RunPhase.COMPLETE
			_enter_current_phase()


## v3 (Demo 1.4): 抽牌视图选中节点牌 → 隐藏视图并进入对应节点
func _on_tarot_node_selected(card_id: String, entry_node_id: String) -> void:
	Log.d("[ExplorationManager] 节点牌选中: %s → %s" % [card_id, entry_node_id])
	if tarot_draw_layer != null:
		tarot_draw_layer.hide_view()
	if entry_node_id.is_empty():
		push_warning("[ExplorationManager] entry_node_id 为空: %s" % card_id)
		return
	RunManager.run_state.advance_to(entry_node_id)
	_enter_current_node()


# =========================================================
# 节点进入
# =========================================================

func _enter_current_node() -> void:
	Log.d("[ExplorationManager] ====== _enter_current_node 入口 ======")
	if RunManager.run_state == null:
		push_error("[ExplorationManager] run_state 为空")
		return

	if not RunManager.run_state.has_current_node():
		Log.d("[ExplorationManager] has_current_node=false → 检查 run_phase")
		if RunManager.run_state.is_complete():
			Log.d("[ExplorationManager] run_phase=COMPLETE → run_completed.emit")
			Events.run_completed.emit()
			return
		# 否则可能是 AWAITING_TAROT_REVEAL → 走 phase 路径
		_enter_current_phase()
		return

	current_node = RunManager.run_state.get_current_node()
	if current_node == null:
		push_error("[ExplorationManager] 未找到节点: %s" % RunManager.run_state.current_node_id)
		Log.d("[ExplorationManager] 未找到节点 → run_completed.emit")
		Events.run_completed.emit()
		return

	Log.d("[ExplorationManager] 进入节点: %s (%s) [type=%s]" % [current_node.id, current_node.display_name, current_node.get_class()])
	Events.node_entered.emit(current_node.id)

	# 进入节点时自动存档（探索/战斗节点开始时）
	if RunManager.character_stats:
		RunManager.character_stats.stage_index += 1
	Log.d("[ExplorationManager] 调用 SaveManager.save_game()...")
	SaveManager.save_game()
	Log.d("[ExplorationManager] SaveManager.save_game 已返回")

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

	# 按类型分发
	if current_node is NarrativeNode:
		_enter_narrative(current_node as NarrativeNode)
	elif current_node is ChoiceNode:
		_enter_choice(current_node as ChoiceNode)
	elif current_node is BattleNode:
		_enter_battle(current_node as BattleNode)
	elif current_node is ShopNode:
		_enter_shop(current_node as ShopNode)
	elif current_node is CardCheckNode:
		_enter_card_check(current_node as CardCheckNode)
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
	await _complete_and_advance(current_node, current_node.next_node_id)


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

	# 执行选项附加效果（设置 flag、塔罗牌堆操控等）
	if not option.on_select_effects.is_empty():
		await RunManager.execute_effects(option.on_select_effects, node.id)
		Log.d("[ExplorationManager] 已执行选项附加效果: %s" % option.label)

	# 跳转（选项 branch_index 优先 → option.next → node.next）
	var next_id := option.next_node_id
	if option.branch_index >= 1 and option.branch_index <= 4:
		var branch_target := node.get_branch_target(option.branch_index)
		if not branch_target.is_empty():
			next_id = branch_target
	if next_id.is_empty():
		next_id = node.next_node_id
	await _complete_and_advance(node, next_id, false)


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
	Log.d("[ExplorationManager] ====== _on_battle_returned 入口: result=%s, current_node=%s ======" % [result, str(current_node)])
	if current_node is BattleNode:
		var node := current_node as BattleNode
		var target := ""
		if result == "Victorious!":
			target = node.get_branch_target(1)
			if target.is_empty():
				target = node.victory_next_node
			await _complete_and_advance(node, target, false)
		else:
			target = node.get_branch_target(2)
			if target.is_empty():
				target = node.defeat_next_node
			if target.is_empty():
				await _apply_completion(node)
				Log.d("[ExplorationManager] 失败且无失败分支 → run_failed.emit")
				Events.run_failed.emit()
			else:
				await _complete_and_advance(node, target, false)
	else:
		# 非战斗节点但收到了战斗返回信号，异常情况
		var cur_type := current_node.get_class() if current_node else "null"
		push_warning("[ExplorationManager] 收到战斗返回但当前节点非 BattleNode (type=%s)" % cur_type)
		Log.d("[ExplorationManager] 异常路径 → _enter_current_node")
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
	await _complete_and_advance(current_node, current_node.next_node_id)


# =========================================================
# CardCheckNode 处理 (P5)
# =========================================================

func _enter_card_check(node: CardCheckNode) -> void:
	state = State.IN_CHECK
	var result: Dictionary = CARD_CHECK_EVALUATOR.evaluate(node, RunManager.character_stats)
	Log.d("[ExplorationManager] 抽卡判定: %s success=%s" % [node.id, str(result.get("success", false))])
	card_check_panel.show_check(node, result)


func _on_card_check_finished(success: bool) -> void:
	if state != State.IN_CHECK:
		return
	if current_node == null or not (current_node is CardCheckNode):
		return
	var node := current_node as CardCheckNode
	if success:
		if node.on_success_effect != null:
			node.on_success_effect.apply(RunManager.character_stats)
	else:
		if node.on_fail_effect != null:
			node.on_fail_effect.apply(RunManager.character_stats)
	var next_id := node.get_branch_target(1) if success else node.get_branch_target(2)
	if next_id.is_empty():
		next_id = node.success_next_node if success else node.fail_next_node
	if next_id.is_empty():
		next_id = node.next_node_id
	await _complete_and_advance(node, next_id, false)


# =========================================================
# SettlementNode 处理 (P4)
# =========================================================

func _enter_settlement(node: SettlementNode) -> void:
	state = State.COMPLETE
	settlement_panel.show_settlement(node)


func _on_settlement_continue() -> void:
	if current_node == null or not (current_node is SettlementNode):
		return
	var node := current_node as SettlementNode
	var next_id := node.get_branch_target(1)
	if next_id.is_empty():
		next_id = node.next_node_id
	if next_id.is_empty():
		await _apply_completion(node)
		Events.run_completed.emit()
		return
	await _complete_and_advance(node, next_id, false)


# =========================================================
# 流程推进
# =========================================================

## 节点完成：执行 on_exit_effect + on_complete_effects
func _apply_completion(node: ExploreNodeBase) -> void:
	if node == null or RunManager.character_stats == null:
		return
	if node.has_exit_effect():
		node.on_exit_effect.apply(RunManager.character_stats)
	if not node.on_complete_effects.is_empty():
		await RunManager.execute_effects(node.on_complete_effects, node.id)


## 四分支：branchN_flag 为空 = 无条件；target 为空 = 不使用
func _resolve_branch(node: ExploreNodeBase, fallback: String) -> String:
	if node == null:
		return fallback
	for i in range(1, 5):
		var target := node.get_branch_target(i)
		if target.is_empty():
			continue
		var flag := node.get_branch_flag(i).strip_edges()
		if flag.is_empty():
			return target
		if _flag_ok(flag, node.get_branch_op(i), node.get_branch_value(i)):
			return target
	return fallback


func _flag_ok(flag: String, op: String, expected: int) -> bool:
	var value := RunManager.character_stats.get_flag(flag)
	match op.strip_edges():
		">":
			return value > expected
		"<":
			return value < expected
		"<=":
			return value <= expected
		"==":
			return value == expected
		"!=":
			return value != expected
		_:
			return value >= expected


func _complete_and_advance(node: ExploreNodeBase, fallback: String, resolve_branch: bool = true) -> void:
	if node == null:
		return
	await _apply_completion(node)
	var next_id := fallback
	if resolve_branch:
		next_id = _resolve_branch(node, fallback)
	if next_id.is_empty():
		push_error("[ExplorationManager] 节点 %s 没有后继，流程中断" % node.id)
		return
	_advance_to(next_id)


func _advance_to(node_id: String) -> void:
	Log.d("[ExplorationManager] ====== _advance_to 入口: node_id=%s ======" % node_id)

	# 推进到下一节点
	Log.d("[ExplorationManager] run_state.advance_to(%s)..." % node_id)
	RunManager.run_state.advance_to(node_id)
	Log.d("[ExplorationManager] advance_to 完成, new current=%s, phase=%d" % [
		RunManager.run_state.current_node_id, RunManager.run_state.run_phase])

	# 进入新节点: 若是塔罗指令($-prefix)→ phase 路径; 否则直接进节点
	if node_id.begins_with("$"):
		_enter_current_phase()
	else:
		Log.d("[ExplorationManager] → _enter_current_node()")
		_enter_current_node()
	Log.d("[ExplorationManager] _advance_to 完成")


# =========================================================
# 信号回调
# =========================================================

func _on_run_completed() -> void:
	state = State.COMPLETE
	Log.d("[ExplorationManager] ====== 周目完成 ======")
	# 周目完成：结束周目并返回主菜单（结算界面由 SettlementNode 负责）
	RunManager.end_run()


func _on_run_failed() -> void:
	if state == State.COMPLETE:
		return
	state = State.COMPLETE
	Log.d("[ExplorationManager] ====== 周目失败 ======")
	RunManager.end_run()
