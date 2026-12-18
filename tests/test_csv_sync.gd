extends Node

# =========================================================
# 数据同步只读校验：Design/Tables CSV 与 Data/Generated 必须一致
# 不写任何文件；有差异即失败
# =========================================================

const NodeCsvScript := preload("res://Core/Nodes/node_csv.gd")
const TABLES_DIR := "res://Design/Tables/"

var _failures := 0


func _ready() -> void:
	Log.d("[test_csv_sync] ====== START ======")
	for table_id in CsvSchema.all().keys():
		var schema := CsvSchema.get_schema(table_id)
		var r := CsvImporter.import_schema(schema, TABLES_DIR, true)
		_assert_true("%s: dry-run 无错误" % table_id, r.ok and r.errors.is_empty())
		if not r.ok:
			continue
		_assert_eq("%s: 无新增" % table_id, str(r.preview.new.size()), "0")
		_assert_eq("%s: 无修改" % table_id, str(r.preview.changed.size()), "0")
		_assert_eq("%s: 无孤儿" % table_id, str(r.preview.orphans.size()), "0")

	var report: Dictionary = NodeCsvScript.import_all(false)
	_assert_true("节点 CSV dry-run ok", bool(report.get("ok", false)))
	_assert_eq("节点 CSV 无待写入", str(int(report.get("written", -1))), "0")
	_assert_eq("节点 CSV 无孤儿", str(int(report.get("orphans", -1))), "0")

	Log.d("[test_csv_sync] ====== END ======")
	if _failures > 0:
		Log.d("[test_csv_sync] FAIL: %d case(s)" % _failures)
		get_tree().quit(1)
		return
	Log.d("[test_csv_sync] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _assert_eq(label: String, actual: Variant, expected: Variant) -> void:
	if str(actual) == str(expected):
		Log.d("  PASS %s" % label)
		return
	Log.d("  FAIL %s: expected=%s, actual=%s" % [label, str(expected), str(actual)])
	_failures += 1


func _assert_true(label: String, cond: bool) -> void:
	if cond:
		Log.d("  PASS %s" % label)
		return
	Log.d("  FAIL %s (期望 true)" % label)
	_failures += 1
