extends Node

# =========================================================
# 周目随机种子 测试 (Demo 1.4 修复)
# 验证：
#   - 新周目默认随机种子（两次 init 种子不同）
#   - 固定 config.run_seed 时种子固定且牌序可复现
# 用法：godot --headless --path . res://tests/test_run_seed.tscn
# =========================================================

const RunStateScript := preload("res://Core/Run/run_state.gd")
const RunSeedScript := preload("res://Core/Run/run_seed.gd")
const Campaign := preload("res://Data/Campaigns/gate_of_boundary.tres")

var _failures := 0


func _ready() -> void:
	Log.d("[test_run_seed] ====== START ======")
	_failures = 0

	var config = RunManager._build_run_config_from_campaign(Campaign)

	# 1. 默认随机：两次 init 种子不同
	config.run_seed = 0
	var a = RunStateScript.new()
	a.init(config)
	var b = RunStateScript.new()
	b.init(config)
	_assert_true("默认随机种子两次不同", a.run_seed != b.run_seed)

	# 2. 固定种子：可复现
	config.run_seed = 12345
	var c = RunStateScript.new()
	c.init(config)
	var d = RunStateScript.new()
	d.init(config)
	_assert_eq("固定种子生效", str(c.run_seed), "12345")
	_assert_true("固定种子牌序可复现", str(c.tarot_state.deck_pending) == str(d.tarot_state.deck_pending))

	# 3. 随机种子下牌序有随机性（多次采样中至少出现两种不同中间牌序）
	config.run_seed = 0
	config.run_seed_text = ""
	var orders := {}
	for _i in range(5):
		var s = RunStateScript.new()
		s.init(config)
		orders[str(s.tarot_state.deck_pending)] = true
	_assert_true("随机种子产生不同牌序", orders.size() > 1)

	# 4. 种子解析
	_test_parse()

	# 5. 文本种子（字母）驱动 + 保留展示文本 + 可复现
	config.run_seed_text = "cthulhu2026"
	config.run_seed = RunSeedScript.parse("cthulhu2026")
	var e = RunStateScript.new()
	e.init(config)
	var f = RunStateScript.new()
	f.init(config)
	_assert_eq("文本种子保留展示", e.run_seed_text, "cthulhu2026")
	_assert_true("文本种子牌序可复现", str(e.tarot_state.deck_pending) == str(f.tarot_state.deck_pending))

	# 6. 周目统一 RNG 可复现 + 存档续接
	config.run_seed = 12345
	config.run_seed_text = ""
	RunManager.run_state = RunStateScript.new()
	RunManager.run_state.init(config)
	var arr1 := [1, 2, 3, 4, 5, 6, 7, 8]
	RunManager.shuffle_array(arr1)
	var idx1: int = RunManager.rand_int(1000)
	var expected_next: int = RunManager.rand_int(1000)
	RunManager.run_state = RunStateScript.new()
	RunManager.run_state.init(config)
	var arr2 := [1, 2, 3, 4, 5, 6, 7, 8]
	RunManager.shuffle_array(arr2)
	_assert_eq("周目 RNG 洗牌可复现", str(arr1), str(arr2))
	_assert_eq("周目 RNG 随机下标可复现", str(idx1), str(RunManager.rand_int(1000)))
	RunManager.run_state = RunStateScript.new()
	RunManager.run_state.init(config)
	RunManager.shuffle_array([1, 2, 3, 4, 5, 6, 7, 8])
	RunManager.rand_int(1000)
	var saved: Dictionary = RunManager.run_state.export_save()
	var restored = RunStateScript.new()
	restored.run_config = config
	restored.load_from_save(saved)
	RunManager.run_state = restored
	_assert_eq("RNG 状态读档续接", str(RunManager.rand_int(1000)), str(expected_next))

	# 7. MonsterDeck 同种子抽牌顺序一致
	var MonsterDeckScript = load("res://Core/Combat/monster_deck.gd")
	RunManager.run_state = RunStateScript.new()
	RunManager.run_state.init(config)
	var md1 = MonsterDeckScript.new()
	var draw1: Array = md1.draw(8)
	RunManager.run_state = RunStateScript.new()
	RunManager.run_state.init(config)
	var md2 = MonsterDeckScript.new()
	var draw2: Array = md2.draw(8)
	var ids1: Array = []
	var ids2: Array = []
	for c1 in draw1:
		ids1.append(str(c1.id))
	for c2 in draw2:
		ids2.append(str(c2.id))
	_assert_eq("MonsterDeck 同种子抽牌顺序一致", str(ids1), str(ids2))
	RunManager.run_state = null

	Log.d("[test_run_seed] ====== END ======")
	if _failures > 0:
		Log.d("[test_run_seed] FAIL: %d cases" % _failures)
		get_tree().quit(1)
	else:
		Log.d("[test_run_seed] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _test_parse() -> void:
	_assert_eq("空输入=0(随机)", str(RunSeedScript.parse("")), "0")
	_assert_eq("纯数字解析", str(RunSeedScript.parse("1234567890")), "1234567890")
	_assert_true("字母解析为哈希", RunSeedScript.parse("cthulhu") == absi("cthulhu".hash()))
	_assert_true("超长数字解析为哈希", RunSeedScript.parse("99999999999999999999999") == absi("99999999999999999999999".hash()))


func _assert_eq(label: String, actual: Variant, expected: Variant) -> void:
	if str(actual) == str(expected):
		Log.d("  PASS %s" % label)
	else:
		_failures += 1
		Log.d("  FAIL %s: actual=%s expected=%s" % [label, str(actual), str(expected)])


func _assert_true(label: String, cond: bool) -> void:
	if cond:
		Log.d("  PASS %s" % label)
	else:
		_failures += 1
		Log.d("  FAIL %s (期望 true)" % label)
