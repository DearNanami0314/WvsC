extends Node

# =========================================================
# 节点路由 / flags / 节点索引回归测试 (Demo 1.9-P6)
# =========================================================

const MANAGER_SCRIPT := preload("res://Scenes/Exploration/exploration_manager.gd")
const MERLIN := preload("res://Data/merlin.tres")
const NODE_INDEX := preload("res://Core/Run/node_index.gd")
const SETTLEMENT_SCENE := preload("res://Scenes/Exploration/settlement_panel.tscn")

var _failures := 0


func _ready() -> void:
	Log.d("[test_node_routing] ====== START ======")
	var old_stats = RunManager.character_stats
	var cs := CharacterStats.new()
	cs.init_from_data(MERLIN)
	RunManager.character_stats = cs

	_test_flags(cs)
	_test_flag_condition(cs)
	await _test_completion_effect(cs)
	_test_branch(cs)
	_test_node_index()
	await _test_settlement_panel()

	RunManager.character_stats = old_stats
	Log.d("[test_node_routing] ====== END ======")
	if _failures > 0:
		Log.d("[test_node_routing] FAIL: %d case(s)" % _failures)
		get_tree().quit(1)
		return
	Log.d("[test_node_routing] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _test_flags(cs: CharacterStats) -> void:
	cs.add_flag("met_alex")
	_assert_eq("布尔 flag = 1", str(cs.get_flag("met_alex")), "1")
	_assert_true("has_flag", cs.has_flag("met_alex"))
	cs.set_flag("progress", 3)
	_assert_eq("int flag", str(cs.get_flag("progress")), "3")
	_assert_eq("负值 flag 不存在", str(cs.get_flag("missing")), "0")

	var loaded := CharacterStats.new()
	loaded.init_from_data(MERLIN)
	loaded.load_from_save(cs.export_save())
	_assert_eq("存档恢复 flag", str(loaded.get_flag("progress")), "3")


func _test_flag_condition(cs: CharacterStats) -> void:
	var cond := ConditionData.new()
	cond.target = "progress"
	cond.comparison = ConditionData.Comparison.FLAG_GTE
	cond.expected_value = 2
	_assert_true("FLAG_GTE 满足", cond.is_met(cs))
	cond.comparison = ConditionData.Comparison.FLAG_LTE
	cond.expected_value = 1
	_assert_true("FLAG_LTE 不满足", not cond.is_met(cs))


func _test_completion_effect(cs: CharacterStats) -> void:
	var effect := ConfiguredEffect.new()
	effect.effect_script_path = "res://Core/Effects/set_flag_effect.gd"
	effect.params = {"flag": "completed", "value": 2}
	var node := ExploreNodeBase.new()
	node.id = "test_complete"
	node.on_complete_effects = [effect]
	var manager = MANAGER_SCRIPT.new()
	await manager.call("_apply_completion", node)
	_assert_eq("完成效果写 flag", str(cs.get_flag("completed")), "2")
	manager.queue_free()


func _test_branch(cs: CharacterStats) -> void:
	var node := ExploreNodeBase.new()
	node.id = "branch_test"
	node.branch1_flag = "progress"
	node.branch1_op = ">="
	node.branch1_value = 2
	node.branch1_target = "high"
	node.branch2_target = "low"

	var manager = MANAGER_SCRIPT.new()
	cs.set_flag("progress", 3)
	_assert_eq("分支1命中", str(manager.call("_resolve_branch", node, "fallback")), "high")
	cs.set_flag("progress", 1)
	_assert_eq("分支2兜底", str(manager.call("_resolve_branch", node, "fallback")), "low")
	manager.queue_free()


func _test_node_index() -> void:
	var node = NODE_INDEX.load_node("prologue")
	_assert_true("全局节点索引可加载", node is ExploreNodeBase)
	_assert_true("全局节点索引有 id", node != null and node.id == "prologue")


func _test_settlement_panel() -> void:
	var panel = SETTLEMENT_SCENE.instantiate()
	add_child(panel)
	var node := SettlementNode.new()
	node.id = "settlement_test"
	node.settlement_title = "结束"
	node.settlement_subtitle = "副标题"
	node.unlock_hint = "解锁提示"
	panel.call("show_settlement", node)
	_assert_true("结算面板显示", panel.visible)
	var got := [false]
	panel.settlement_continue_requested.connect(func(): got[0] = true)
	var button = panel.get("continue_button")
	button.pressed.emit()
	_assert_true("结算面板继续信号", bool(got[0]))
	panel.queue_free()


func _assert_true(label: String, cond: bool) -> void:
	if cond:
		Log.d("  PASS %s" % label)
	else:
		_failures += 1
		Log.d("  FAIL %s (期望 true)" % label)


func _assert_eq(label: String, actual: Variant, expected: Variant) -> void:
	if str(actual) == str(expected):
		Log.d("  PASS %s" % label)
	else:
		_failures += 1
		Log.d("  FAIL %s: actual=%s expected=%s" % [label, str(actual), str(expected)])
