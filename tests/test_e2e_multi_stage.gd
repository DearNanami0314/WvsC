extends Node

# =========================================================
# P7-T2: 多关塔罗流程 e2e 单测
# 构造 2 关独立 RunConfig (start_screen + final_screen)
#   - 关1: 2 张牌 (start 叙事 + end 过渡到关2)
#   - 关2: 2 张牌 (start 叙事 + end 含 settlement 走 $run_end)
# 验证 $stage_end 切关 + current_stage_index 推进 + 关末 TarotState 重置
# 用法: godot --headless --path . res://tests/test_e2e_multi_stage.tscn
# =========================================================

const TarotCardScript := preload("res://CustomResources/tarot_card.gd")
const TarotDeckScript := preload("res://CustomResources/tarot_deck.gd")
const NarrativeNodeScript := preload("res://CustomResources/narrative_node.gd")
const SettlementNodeScript := preload("res://CustomResources/settlement_node.gd")

var _failures := 0


func _ready() -> void:
	Log.d("[test_e2e_multi_stage] ====== START ======")
	_failures = 0

	# 1. 构造 2 关 RunConfig
	var config := RunConfig.new()
	config.run_id = "test_multi_stage"
	config.display_name = "多关测试"
	config.character_data = RunManager.MERLIN_DATA
	config.start_stage_id = "test_stage1"

	# === 关 1: 2 张牌 ===
	# 关1叙事节点
	var n1_stage1 := NarrativeNodeScript.new()
	n1_stage1.id = "stage1_intro"
	n1_stage1.display_name = "第一关开始"
	n1_stage1.narrative_text = "第一关开始"
	n1_stage1.speaker = "旁白"
	n1_stage1.next_node_id = "$stage_end"   # 关1只有1个节点, 完了即关末

	# 关1 stage_start 牌
	var c1_start := TarotCardScript.new()
	c1_start.card_id = "stage1_start"
	c1_start.display_name = "关1起始"
	c1_start.is_stage_start = true
	c1_start.entry_node_id = "stage1_intro"
	c1_start.tags = PackedStringArray(["narrative"])
	c1_start.node_pool.append(n1_stage1)

	# 关1 stage_end 牌 (其节点链直接跳 $stage_end)
	# 设计: stage_end 牌也有 entry_node, 走完到 $stage_end
	# 简化: 关1只用1张牌 is_stage_start 同时 is_stage_end? 不行, 那就只1张牌
	# 重新设计: 关1 2张牌, 中间1张过渡叙事
	var n2_stage1 := NarrativeNodeScript.new()
	n2_stage1.id = "stage1_mid"
	n2_stage1.display_name = "关1中段"
	n2_stage1.narrative_text = "关1中段叙事"
	n2_stage1.speaker = "旁白"
	n2_stage1.next_node_id = "$stage_end"   # 关1末张组末跳 $stage_end

	var c1_end := TarotCardScript.new()
	c1_end.card_id = "stage1_end"
	c1_end.display_name = "关1末张"
	c1_end.is_stage_end = true
	c1_end.entry_node_id = "stage1_mid"
	c1_end.tags = PackedStringArray(["narrative"])
	c1_end.node_pool.append(n2_stage1)
	# 关1首张 entry 改: 走完到 stage1_mid 而非 $stage_end
	n1_stage1.next_node_id = "stage1_mid"

	# 关1 deck
	var stage1 := TarotDeckScript.new()
	stage1.deck_id = "test_stage1"
	stage1.display_name = "测试关1"
	stage1.cards.append(c1_start)
	stage1.cards.append(c1_end)

	# === 关 2: 2 张牌 ===
	var n1_stage2 := NarrativeNodeScript.new()
	n1_stage2.id = "stage2_intro"
	n1_stage2.display_name = "第二关开始"
	n1_stage2.narrative_text = "第二关开始"
	n1_stage2.speaker = "旁白"
	n1_stage2.next_node_id = "stage2_final"

	var n2_stage2 := NarrativeNodeScript.new()
	n2_stage2.id = "stage2_final"
	n2_stage2.display_name = "第二关末"
	n2_stage2.narrative_text = "第二关末叙事"
	n2_stage2.speaker = "旁白"
	n2_stage2.next_node_id = "$run_end"

	var c2_start := TarotCardScript.new()
	c2_start.card_id = "stage2_start"
	c2_start.display_name = "关2起始"
	c2_start.is_stage_start = true
	c2_start.entry_node_id = "stage2_intro"
	c2_start.tags = PackedStringArray(["narrative"])
	c2_start.node_pool.append(n1_stage2)

	var c2_end := TarotCardScript.new()
	c2_end.card_id = "stage2_end"
	c2_end.display_name = "关2末张"
	c2_end.is_stage_end = true
	c2_end.entry_node_id = "stage2_final"
	c2_end.tags = PackedStringArray(["narrative"])
	c2_end.node_pool.append(n2_stage2)
	n1_stage2.next_node_id = "stage2_final"

	var stage2 := TarotDeckScript.new()
	stage2.deck_id = "test_stage2"
	stage2.display_name = "测试关2"
	stage2.cards.append(c2_start)
	stage2.cards.append(c2_end)

	config.stages.append(stage1)
	config.stages.append(stage2)
	config.special_tarot_pool = []

	# 2. 启动新周目
	RunManager.character_stats = RunManager.CHARACTER_STATS_SCRIPT.new()
	RunManager.character_stats.init_from_data(config.character_data)
	if RunManager.character_stats.loop_count == 0:
		RunManager.character_stats.loop_count = 1
	RunManager.run_state = RunState.new()
	RunManager.run_state.init(config)

	_assert_eq("初始 run_phase = AWAITING_TAROT_REVEAL (1)", str(RunManager.run_state.run_phase), "1")
	_assert_eq("初始 current_stage_index = 0", RunManager.run_state.tarot_state.current_stage_index, 0)
	_assert_eq("初始 deck_pending = 2 (关1)", str(RunManager.get_pending_deck_count()), "2")

	# 3. 翻关1首张
	var c1 = await RunManager.reveal_next_tarot()
	_assert_true("关1首张翻出", c1 != null)
	_assert_eq("关1首张 entry = stage1_intro", c1.entry_node_id, "stage1_intro")
	RunManager.run_state.advance_to(c1.entry_node_id)
	# 走 stage1_intro → stage1_mid → $stage_end
	_run_node_chain(c1)
	# 关1末张牌应该已被消化, 但 $stage_end 会自动切到关2
	_assert_eq("$stage_end 后 current_stage_index = 1", RunManager.run_state.tarot_state.current_stage_index, 1)
	_assert_eq("$stage_end 后 run_phase = AWAITING_TAROT_REVEAL (1)", str(RunManager.run_state.run_phase), "1")
	_assert_eq("关2 deck_pending = 2", str(RunManager.get_pending_deck_count()), "2")

	# 4. 翻关2首张
	var c2 = await RunManager.reveal_next_tarot()
	_assert_true("关2首张翻出", c2 != null)
	_assert_eq("关2首张 entry = stage2_intro", c2.entry_node_id, "stage2_intro")
	RunManager.run_state.advance_to(c2.entry_node_id)
	_run_node_chain(c2)
	# 走完关2末张 → $run_end
	_assert_eq("$run_end 后 run_phase = COMPLETE (3)", str(RunManager.run_state.run_phase), "3")
	_assert_true("周目完成 is_complete()", RunManager.run_state.is_complete())

	# 5. 清理
	RunManager.run_state = null
	RunManager.character_stats = null

	Log.d("[test_e2e_multi_stage] ====== END ======")
	if _failures > 0:
		Log.d("[test_e2e_multi_stage] FAIL: %d cases" % _failures)
		get_tree().quit(1)
	else:
		Log.d("[test_e2e_multi_stage] ALL PASS")
		get_tree().quit(0)


# 模拟走某张牌的节点链: entry → ... → 组末 $tarot_reveal / $stage_end / $run_end
# 末节点 next_node_id 是 $-prefix → 调 advance_to 触发 _handle_tarot_directive
func _run_node_chain(card: TarotCard) -> void:
	var cur_id: String = card.entry_node_id
	var safety: int = 0
	while not cur_id.is_empty() and not cur_id.begins_with("$") and safety < 20:
		safety += 1
		var node = RunManager.run_state.get_node_by_id(cur_id)
		if node == null:
			Log.d("[test_e2e_multi_stage] WARN: 节点未找到 %s" % cur_id)
			break
		# 触发 completion_flags
		for flag in node.completion_flags:
			RunManager.character_stats.add_flag(flag)
		# 按 node 类型取下一 id (BattleNode 用 victory_next_node)
		if node is BattleNode:
			var bn := node as BattleNode
			cur_id = bn.victory_next_node
		else:
			cur_id = node.next_node_id
	RunManager.run_state.advance_to(cur_id)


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