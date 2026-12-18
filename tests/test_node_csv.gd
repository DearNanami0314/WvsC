extends Node

# =========================================================
# 节点 CSV / 迁移验收 (Demo 1.9-P6)
# =========================================================

const NODE_INDEX := preload("res://Core/Run/node_index.gd")
const NODE_CSV := preload("res://Core/Nodes/node_csv.gd")
const NODE_INDEX_BUILDER := preload("res://Core/Nodes/node_index_builder.gd")
const TYPES: Array[String] = ["narrative", "choice", "battle", "shop", "settlement", "card_check"]

var _failures := 0


func _ready() -> void:
	Log.d("[test_node_csv] ====== START ======")
	_test_index()
	_test_index_builder()
	_test_narrative_migration()
	_test_choice()
	_test_battle_branch()
	_test_csv_files()
	_test_dag_validation()
	Log.d("[test_node_csv] ====== END ======")
	if _failures > 0:
		Log.d("[test_node_csv] FAIL: %d case(s)" % _failures)
		get_tree().quit(1)
		return
	Log.d("[test_node_csv] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _test_index() -> void:
	_assert_eq("索引节点数", str(NODE_INDEX.all_ids().size()), "21")
	for id in NODE_INDEX.all_ids():
		var n = NODE_INDEX.load_node(str(id))
		_assert_true("节点可加载 %s" % str(id), n != null)


func _test_index_builder() -> void:
	var report: Dictionary = NODE_INDEX_BUILDER.build(true)
	_assert_true("索引构建成功", bool(report.get("ok", false)))
	_assert_eq("索引构建节点数", str(int(report.get("nodes", 0))), "21")


func _test_narrative_migration() -> void:
	var n = NODE_INDEX.load_node("prologue")
	_assert_true("prologue 存在", n != null)
	if n == null:
		return
	_assert_eq("prologue branch1", str(n.branch1_target), "$tarot_reveal")
	_assert_true("prologue 完成效果存在", not n.on_complete_effects.is_empty())
	if not n.on_complete_effects.is_empty():
		var e = n.on_complete_effects[0]
		_assert_eq("完成效果脚本", str(e.effect_script_path), "res://Core/Effects/set_flag_effect.gd")
		_assert_eq("完成效果 flag", str(e.params.get("flag", "")), "investigation_started")


func _test_choice() -> void:
	var n = NODE_INDEX.load_node("fool_event")
	_assert_true("fool_event 存在", n != null)
	if n == null:
		return
	_assert_eq("fool_event 选项数", str(n.options.size()), "2")
	if n.options.size() >= 2:
		_assert_eq("fool_event 选项1金币", str(n.options[0].effect.gold_change), "3")
		_assert_eq("fool_event 选项2伤害", str(n.options[1].effect.damage_amount), "1")

	var j = NODE_INDEX.load_node("justice_event")
	_assert_true("justice_event 存在", j != null)
	if j == null:
		return
	_assert_eq("justice_event 选项数", str(j.options.size()), "2")
	if j.options.size() >= 2:
		var e0 = j.options[0].on_select_effects
		_assert_eq("justice 选项1效果数", str(e0.size()), "2")
		if e0.size() >= 2:
			_assert_eq("justice 选项1先设 flag", str(e0[0].effect_script_path), "res://Core/Effects/set_flag_effect.gd")
			_assert_eq("justice 选项1 flag", str(e0[0].params.get("flag", "")), "justice_chose_leave")
			_assert_eq("justice 选项1再操纵牌堆", str(e0[1].effect_script_path), "res://Core/Effects/tarot_manipulation_effect.gd")


func _test_battle_branch() -> void:
	var n = NODE_INDEX.load_node("boss")
	_assert_true("boss 存在", n != null)
	if n == null:
		return
	_assert_eq("boss 胜利分支", str(n.branch1_target), "settlement")
	_assert_eq("boss 旧胜利字段保留", str(n.victory_next_node), "settlement")


func _test_csv_files() -> void:
	for stage in ["stage1_abyss_whispers", "hidden"]:
		var any := false
		for type in TYPES:
			if FileAccess.file_exists("res://Design/Tables/tarot/%s/%s_nodes.csv" % [stage, type]):
				any = true
				break
		_assert_true("%s 至少一张节点 CSV" % stage, any)


func _test_dag_validation() -> void:
	var valid := [_dag_entry("a", "b"), _dag_entry("b", "$run_end")]
	var report := {"errors": []}
	NODE_CSV._validate_graph(valid, report)
	_assert_eq("合法 DAG 无错误", str(report.errors.size()), "0")

	var missing := [_dag_entry("a", "missing")]
	report = {"errors": []}
	NODE_CSV._validate_graph(missing, report)
	_assert_true("目标不存在被拦截", _has_error(report, "目标不存在"))

	var cyclic := [_dag_entry("a", "b"), _dag_entry("b", "a")]
	report = {"errors": []}
	NODE_CSV._validate_graph(cyclic, report)
	_assert_true("节点环被拦截", _has_error(report, "节点环"))

	var self_loop := [_dag_entry("a", "a")]
	report = {"errors": []}
	NODE_CSV._validate_graph(self_loop, report)
	_assert_true("自环被拦截", _has_error(report, "自环"))

	var duplicate := [_dag_entry("a", ""), _dag_entry("a", "")]
	report = {"errors": []}
	NODE_CSV._validate_graph(duplicate, report)
	_assert_true("全局 id 重复被拦截", _has_error(report, "全局 id 重复"))


func _dag_entry(id: String, next_id: String) -> Dictionary:
	var n := NarrativeNode.new()
	n.id = id
	n.next_node_id = next_id
	return {"node": n, "type": "narrative", "path": "", "source": "test"}


func _has_error(report: Dictionary, keyword: String) -> bool:
	for e in report.errors:
		if str(e).contains(keyword):
			return true
	return false


func _assert_true(label: String, value: bool) -> void:
	if value:
		Log.d("  PASS " + label)
	else:
		_failures += 1
		Log.d("  FAIL " + label)


func _assert_eq(label: String, actual: String, expected: String) -> void:
	if actual == expected:
		Log.d("  PASS " + label)
	else:
		_failures += 1
		Log.d("  FAIL %s: 实际=%s 期望=%s" % [label, actual, expected])

