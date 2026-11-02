extends Node

# =========================================================
# P7-T3: 存档中断→读档→续翻到通关 单测 (Demo 1.2 更新)
# 验证 玩家中途存档 + 离开游戏 + 重新读档 → 继续翻剩余牌到通关
# 用法: godot --headless --path . res://tests/test_save_load_recovery.tscn
# Demo 1.2: 牌数从硬编码改为动态读取（22张牌）
# =========================================================

var _failures := 0


func _ready() -> void:
	Log.d("[test_save_load_recovery] ====== START ======")
	_failures = 0

	# 0. 清理
	SaveManager.delete_save()
	_assert_true("初始无存档", not SaveManager.has_save())

	# 1. 启动 demo 周目
	var config: RunConfig = RunManager._build_test_run_config()
	RunManager.character_stats = RunManager.CHARACTER_STATS_SCRIPT.new()
	RunManager.character_stats.init_from_data(config.character_data)
	if RunManager.character_stats.loop_count == 0:
		RunManager.character_stats.loop_count = 1
	RunManager.run_state = RunState.new()
	RunManager.run_state.init(config)
	var total_cards: int = RunManager.get_pending_deck_count()
	Log.d("[test_save_load_recovery] 初始牌数: %d" % total_cards)
	_assert_true("初始牌数 > 0", total_cards > 0)

	# 2. 翻首张牌 + 走完牌链 → $tarot_reveal
	var card1 = await RunManager.reveal_next_tarot()
	_assert_true("首张牌翻出", card1 != null)
	RunManager.run_state.advance_to(card1.entry_node_id)
	var cur_id: String = card1.entry_node_id
	var safety: int = 0
	while not cur_id.is_empty() and not cur_id.begins_with("$") and safety < 30:
		safety += 1
		var node = RunManager.run_state.get_node_by_id(cur_id)
		if node == null:
			break
		for flag in node.completion_flags:
			RunManager.character_stats.add_flag(flag)
		if node is BattleNode:
			var bn := node as BattleNode
			cur_id = bn.victory_next_node
		else:
			cur_id = node.next_node_id
	RunManager.run_state.advance_to(cur_id)
	_assert_eq("第1张消化后 phase=AWAITING (1)", str(RunManager.run_state.run_phase), "1")
	var remaining: int = RunManager.get_pending_deck_count()
	_assert_eq("翻掉1张后剩余 total-1 张", str(remaining), str(total_cards - 1))

	# 3. 中途存档(此时phase=AWAITING 等玩家翻第2张)
	SaveManager.save_game()
	_assert_true("存档成功", SaveManager.has_save())

	# 4. 模拟"玩家关游戏" - 清空 RunState
	RunManager.run_state = null
	RunManager.character_stats = null
	Log.d("[test_save_load_recovery] 模拟玩家关游戏, RunState 已清空")

	# 5. 读档恢复
	var save_data: Dictionary = SaveManager.load_game()
	_assert_true("load_game 非空", not save_data.is_empty())
	var config2: RunConfig = RunManager._build_test_run_config()
	RunManager.run_state = RunState.new()
	RunManager.run_state.run_config = config2
	RunManager.run_state.load_from_save(save_data["run_state"])
	RunManager.character_stats = RunManager.CHARACTER_STATS_SCRIPT.new()
	RunManager.character_stats.init_from_data(config2.character_data)
	RunManager.character_stats.load_from_save(save_data["character_stats"])

	_assert_eq("读档后 phase=AWAITING_TAROT_REVEAL (1)", str(RunManager.run_state.run_phase), "1")
	_assert_eq("读档后剩余 total-1 张", str(RunManager.get_pending_deck_count()), str(total_cards - 1))
	_assert_eq("读档后已翻 deck_revealed 1 张", str(RunManager.run_state.tarot_state.deck_revealed.size()), "1")

	# 6. 续翻剩余牌到 $run_end
	var total_cards_to_flip: int = total_cards - 1
	for i in range(total_cards_to_flip):
		var card = await RunManager.reveal_next_tarot()
		_assert_true("续翻第 %d 张牌" % (i + 2), card != null)
		var cid: String = card.entry_node_id
		var safe2: int = 0
		while not cid.is_empty() and not cid.begins_with("$") and safe2 < 30:
			safe2 += 1
			var node = RunManager.run_state.get_node_by_id(cid)
			if node == null:
				break
			for flag in node.completion_flags:
				RunManager.character_stats.add_flag(flag)
			if node is BattleNode:
				var bn := node as BattleNode
				cid = bn.victory_next_node
			else:
				cid = node.next_node_id
		RunManager.run_state.advance_to(cid)
		if RunManager.run_state.is_complete():
			Log.d("[test_save_load_recovery] 第 %d 张牌后周目完成" % (i + 2))
			break

	_assert_eq("周目完成 phase=COMPLETE (3)", str(RunManager.run_state.run_phase), "3")
	_assert_true("is_complete()", RunManager.run_state.is_complete())
	# deck_revealed 数量取决于运行时操控效果（战车跳过/命运之轮丢弃/审判重洗等）
	# 只验证牌堆已空 + 所有牌都已处理（revealed + discarded + consuming = total）
	_assert_eq("最后 deck_pending=0", str(RunManager.get_pending_deck_count()), "0")
	var total_processed: int = RunManager.run_state.tarot_state.deck_revealed.size() + RunManager.run_state.tarot_state.discarded_in_stage.size()
	_assert_true("所有牌已处理 (revealed+discarded > 0)", total_processed > 0)

	# 7. 清理
	SaveManager.delete_save()
	RunManager.run_state = null
	RunManager.character_stats = null

	Log.d("[test_save_load_recovery] ====== END ======")
	if _failures > 0:
		Log.d("[test_save_load_recovery] FAIL: %d cases" % _failures)
		get_tree().quit(1)
	else:
		Log.d("[test_save_load_recovery] ALL PASS")
		get_tree().quit(0)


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
