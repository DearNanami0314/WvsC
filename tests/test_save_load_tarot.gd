extends Node

# =========================================================
# P6-T3: 塔罗存档 e2e 单测 (Demo 1.2 更新)
# 验证 存档→读档→tarot_state/run_phase 完整恢复 + save_version 检查
# 用法: godot --headless --path . res://tests/test_save_load_tarot.tscn
# Demo 1.2: 牌数从硬编码改为动态读取（22张牌）
# =========================================================

var _failures := 0


func _ready() -> void:
	Log.d("[test_save_load_tarot] ====== START ======")
	_failures = 0

	# 0. 清理旧存档(若存在)
	SaveManager.delete_save()
	_assert_true("初始无存档", not SaveManager.has_save())

	# 1. 构造 RunConfig + 启动新周目
	var config: RunConfig = RunManager._build_test_run_config()
	RunManager.character_stats = RunManager.CHARACTER_STATS_SCRIPT.new()
	RunManager.character_stats.init_from_data(config.character_data)
	if RunManager.character_stats.loop_count == 0:
		RunManager.character_stats.loop_count = 1
	RunManager.run_state = RunState.new()
	RunManager.run_state.init(config)

	var total_cards: int = RunManager.get_pending_deck_count()
	Log.d("[test_save_load_tarot] 初始牌数: %d" % total_cards)
	_assert_true("初始 run_phase = AWAITING_TAROT_REVEAL (1)", RunManager.run_state.run_phase == 1)
	_assert_true("初始 deck_pending > 0", total_cards > 0)

	# 2. 翻首张牌（魔术师）+ 进入其入口节点
	var card1 = await RunManager.reveal_next_tarot()
	_assert_true("首张牌翻出", card1 != null)
	RunManager.run_state.advance_to(card1.entry_node_id)
	var remaining_after_flip: int = RunManager.get_pending_deck_count()
	_assert_eq("翻掉1张后 deck_pending = total-1", str(remaining_after_flip), str(total_cards - 1))

	# 3. 存档
	var saved: bool = SaveManager.save_game()
	_assert_true("save_game 返回 true", saved)
	_assert_true("存档已存在", SaveManager.has_save())

	# 4. 在文件系统兜一圈验证 JSON 字段 (用 FileAccess 直接读)
	var json_raw := FileAccess.open(SaveManager.SAVE_PATH, FileAccess.READ)
	var json_str := json_raw.get_as_text() if json_raw else ""
	json_raw.close()
	_assert_true("JSON 文件非空", json_str.length() > 0)
	var json := JSON.new()
	_assert_eq("JSON 解析成功", str(json.parse(json_str) == OK), "true")
	var parsed = json.data
	_assert_eq("save_version == 3", str(int(parsed.get("save_version", 0))), "3")
	_assert_eq("run_state.run_phase == 0 (IN_NODE)", str(int(parsed.get("run_state", {}).get("run_phase", -1))), "0")
	_assert_eq("tarot_state 存在", str(parsed.get("run_state", {}).has("tarot_state")), "true")
	var ts: Dictionary = parsed.get("run_state", {}).get("tarot_state", {})
	_assert_eq("tarot_state.deck_pending size = total-1", str(ts.get("deck_pending", []).size()), str(total_cards - 1))
	_assert_eq("tarot_state.deck_consuming size = 1", str(ts.get("deck_consuming", []).size()), "1")
	_assert_eq("tarot_state.current_stage_index = 0", str(int(ts.get("current_stage_index", -1))), "0")

	# 5. 清 RunState → 用 SaveManager.load_game 重建 → 验证恢复完整
	RunManager.run_state = null
	var save_data: Dictionary = SaveManager.load_game()
	_assert_true("load_game 非空", not save_data.is_empty())

	var config2: RunConfig = RunManager._build_test_run_config()
	RunManager.run_state = RunState.new()
	RunManager.run_state.run_config = config2
	RunManager.run_state.load_from_save(save_data["run_state"])

	_assert_eq("恢复 run_phase = IN_NODE (0)", str(RunManager.run_state.run_phase), "0")
	_assert_true("恢复 tarot_state 不为 null", RunManager.run_state.tarot_state != null)
	_assert_eq("恢复 deck_pending = total-1", str(RunManager.get_pending_deck_count()), str(total_cards - 1))
	_assert_eq("恢复 deck_consuming = 1", str(RunManager.run_state.tarot_state.deck_consuming.size()), "1")
	_assert_eq("恢复 current_card_id", TarotState.card_id_of(RunManager.run_state.tarot_state.current_card_id), card1.card_id)
	_assert_eq("恢复 current_stage_index = 0", str(RunManager.run_state.tarot_state.current_stage_index), "0")

	# 6. 测不兼容版本逻辑: 手动写旧 v1 存档 → load_game 应拒绝并删档
	var bad_v1 := {
		"save_version": 1,
		"timestamp": "test",
		"run_config_id": "demo_run",
		"run_state": {"current_node_id": "prologue"},
	}
	var f := FileAccess.open(SaveManager.SAVE_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(bad_v1))
	f.close()
	_assert_true("v1 旧版存到盘", SaveManager.has_save())
	var bad_result: Dictionary = SaveManager.load_game()
	_assert_eq("load_game 拒绝 v1 旧版返回空", str(bad_result.is_empty()), "true")
	_assert_true("load_game 不删除 v1 旧档文件", SaveManager.has_save())

	# 6.5 测 v2 -> v3 迁移：补版本号并通过结构校验
	var v2_save := {
		"save_version": 2,
		"run_config_id": "gate_of_boundary",
		"run_state": {"run_phase": 1},
		"character_stats": {"character_id": "merlin"},
	}
	var fv2 := FileAccess.open(SaveManager.SAVE_PATH, FileAccess.WRITE)
	fv2.store_string(JSON.stringify(v2_save))
	fv2.close()
	var migrated: Dictionary = SaveManager.load_game()
	_assert_true("v2 存档可迁移加载", not migrated.is_empty())
	_assert_eq("迁移后 save_version == 3", str(int(migrated.get("save_version", 0))), "3")

	# 7. 测损坏 JSON: 写垃圾 → load_game 应拒绝并保留原档
	var f2 := FileAccess.open(SaveManager.SAVE_PATH, FileAccess.WRITE)
	f2.store_string("not_a_json{")
	f2.close()
	var bad_json_result: Dictionary = SaveManager.load_game()
	_assert_eq("load_game 拒绝损坏 JSON 返回空", str(bad_json_result.is_empty()), "true")
	_assert_true("脏 JSON 原文件保留", SaveManager.has_save())

	# 8. 清理最后的存档
	SaveManager.delete_save()
	RunManager.run_state = null
	RunManager.character_stats = null

	Log.d("[test_save_load_tarot] ====== END ======")
	if _failures > 0:
		Log.d("[test_save_load_tarot] FAIL: %d cases" % _failures)
		get_tree().quit(1)
	else:
		Log.d("[test_save_load_tarot] ALL PASS")
		preload("res://Core/Debug/headless_exit.gd").success()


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
