extends Node

# =========================================================
# 真实战役「界之门」塔罗流程 e2e（数据驱动）
# 验证：RunConfig 结构 → RunState.init → reveal_next_tarot + advance_to 完整通跑
# 特点：不硬编码牌数 / 节点 id / run_id —— 全部从真实战役数据推导，
#        数据改动（加牌/改节点）不会让本测试失效。
# 用法：godot --headless --path . res://tests/test_e2e_tarot_flow.tscn
# =========================================================

var _failures := 0
var _passed_nodes: Array = []


func _ready() -> void:
	Log.d("[test_e2e_tarot_flow] ====== START ======")
	_failures = 0
	_passed_nodes.clear()

	# 1. 构建真实战役配置
	var config: RunConfig = RunManager._build_run_config_from_campaign(RunManager.GATE_OF_BOUNDARY_CAMPAIGN)
	_assert_true("配置含 stages", config != null and config.stages.size() >= 1)
	if config == null or config.stages.is_empty():
		_finish()
		return
	var stage0: TarotDeck = config.stages[0]
	_assert_true("stage0 配置有效 (TarotDeck.validate)", stage0 != null and stage0.is_valid())
	if stage0 == null:
		_finish()
		return

	# 结构不变量（从数据推导，不写死数字）
	var start_n := 0
	var end_n := 0
	for c in stage0.cards:
		if c == null:
			continue
		if c.is_stage_start:
			start_n += 1
		if c.is_stage_end:
			end_n += 1
	var deck_size: int = stage0.cards.size()
	_assert_eq("恰有 1 张 is_stage_start", str(start_n), "1")
	_assert_eq("恰有 1 张 is_stage_end", str(end_n), "1")

	# 2. 启动周目
	RunManager.character_stats = RunManager.CHARACTER_STATS_SCRIPT.new()
	RunManager.character_stats.init_from_data(config.character_data)
	RunManager.run_state = RunState.new()
	RunManager.run_state.init(config)

	_assert_true("tarot_state 初始化完成", RunManager.run_state.tarot_state != null)
	_assert_true("起始为等待抽牌 AWAITING", RunManager.run_state.is_awaiting_tarot_reveal())
	_assert_eq("初始 deck_pending == 牌堆大小", str(RunManager.get_pending_deck_count()), str(deck_size))

	# 顶牌必须是 is_stage_start
	var ts = RunManager.run_state.tarot_state
	var top_handle: String = ts.deck_pending[ts.deck_pending.size() - 1]
	var top_card: TarotCard = stage0.get_card_by_id(TarotState.card_id_of(top_handle))
	_assert_true("顶牌是 is_stage_start", top_card != null and top_card.is_stage_start)

	# 3. 循环推进：翻牌 → 走该牌节点链 → $tarot_reveal 回到等待抽牌，直到周目完成
	var revealed := 0
	var safety := 0
	while not RunManager.run_state.is_complete() and safety < 500:
		safety += 1
		if RunManager.run_state.is_awaiting_tarot_reveal():
			var card: TarotCard = await RunManager.reveal_next_tarot()
			if card == null:
				break
			revealed += 1
			if card.is_node_card():
				_assert_true("第 %d 张 entry 节点可解析" % revealed,
					RunManager.run_state.get_node_by_id(card.entry_node_id) != null)
				RunManager.run_state.advance_to(card.entry_node_id)
				_walk_current_chain()
			else:
				# 效果牌（如命运之轮）无入口节点 → 直接消化，回到等待抽牌
				RunManager.run_state.advance_to("$tarot_reveal")
		else:
			_walk_current_chain()

	# 4. 结果断言
	_assert_true("周目最终完成 is_complete()", RunManager.run_state.is_complete())
	_assert_eq("完成时 deck_pending 为空", str(RunManager.get_pending_deck_count()), "0")
	_assert_eq("翻出的牌数 == 牌堆大小", str(revealed), str(deck_size))
	_assert_eq("run_phase == COMPLETE", str(RunManager.run_state.run_phase), str(RunState.RunPhase.COMPLETE))

	# 清理
	RunManager.run_state = null
	RunManager.character_stats = null

	Log.d("[test_e2e_tarot_flow] 累计走过节点: %s" % str(_passed_nodes))
	_finish()


# 从当前节点沿 next_node_id / victory_next_node 走到 $-指令并 advance_to
func _walk_current_chain() -> void:
	var safety := 0
	var cur_id: String = RunManager.run_state.current_node_id
	while not cur_id.is_empty() and not cur_id.begins_with("$") and safety < 60:
		safety += 1
		var node = RunManager.run_state.get_current_node()
		if node == null or node.id != cur_id:
			node = RunManager.run_state.get_node_by_id(cur_id)
		if node == null:
			Log.d("[test_e2e_tarot_flow] WARN: 节点未找到 %s" % cur_id)
			return
		_passed_nodes.append(cur_id)
		for flag in node.completion_flags:
			RunManager.character_stats.add_flag(flag)
		if node is BattleNode:
			cur_id = (node as BattleNode).victory_next_node
		else:
			cur_id = node.next_node_id
	if cur_id.begins_with("$"):
		RunManager.run_state.advance_to(cur_id)


func _finish() -> void:
	Log.d("[test_e2e_tarot_flow] ====== END ======")
	if _failures > 0:
		Log.d("[test_e2e_tarot_flow] FAIL: %d cases" % _failures)
		get_tree().quit(1)
	else:
		Log.d("[test_e2e_tarot_flow] ALL PASS")
	get_tree().quit(0)


# =========================================================
# 断言辅助
# =========================================================
func _assert_eq(label: String, actual: Variant, expected: Variant) -> void:
	if str(actual) == str(expected):
		Log.d("  PASS %s" % label)
		return
	Log.d("  FAIL %s: expected=%s, actual=%s" % [label, expected, actual])
	_failures += 1


func _assert_true(label: String, cond: bool) -> void:
	if cond:
		Log.d("  PASS %s" % label)
		return
	Log.d("  FAIL %s: 期望 true" % label)
	_failures += 1
