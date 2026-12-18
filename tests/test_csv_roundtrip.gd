extends Node

# =========================================================
# CSV ↔ .tres 往返一致性测试
# 对每张表：导出真实数据 → 写入临时 CSV → 导入到临时 .tres 目录
#          → 再导出 → 与第一次导出逐字节比对
# 非破坏性：导入目标是 res://Generated/_csvtest/，不动真实 Data/
# =========================================================

const TABLES_DIR := "res://Generated/_csvtest/tables/"
const OUT_ROOT := "res://Generated/_csvtest/"

var _failures := 0


func _ready() -> void:
	Log.d("[test_csv_roundtrip] ====== START ======")
	_failures = 0
	_rmrf(OUT_ROOT)
	_ensure_dir(TABLES_DIR)

	for table_id in CsvSchema.all().keys():
		_roundtrip(table_id)
	_test_registry()
	_test_codec()

	_rmrf(OUT_ROOT)   # 清理临时产物
	Log.d("[test_csv_roundtrip] ====== END ======")
	if _failures > 0:
		Log.d("[test_csv_roundtrip] FAIL: %d cases" % _failures)
		get_tree().quit(1)
	else:
		Log.d("[test_csv_roundtrip] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _roundtrip(table_id: String) -> void:
	var schema := CsvSchema.get_schema(table_id)
	_assert_true("%s: schema 存在" % table_id, not schema.is_empty())
	if schema.is_empty():
		return

	# 1. 导出真实数据
	var ex1 := CsvExporter.export_schema(schema)
	_assert_true("%s: 导出成功" % table_id, ex1.ok)
	if not ex1.ok:
		for e in ex1.error:
			Log.d("   %s" % e)
		return
	for fname in ex1.files.keys():
		CsvIO.write_file(TABLES_DIR + fname, ex1.files[fname])

	# 2. 导入到临时目录
	var temp: Dictionary = schema.duplicate(true)
	temp["folder"] = OUT_ROOT + table_id + "/"
	temp["registry"] = ""
	_ensure_dir(str(temp["folder"]))
	var im := CsvImporter.import_schema(temp, TABLES_DIR)
	for e in im.errors:
		Log.d("   ERR %s" % e)
	_assert_true("%s: 导入无错误" % table_id, im.ok and im.errors.is_empty())
	if not im.ok:
		return
	var main_rows: int = (ex1.files[str(schema["csv"])] as Array).size() - 1
	_assert_eq("%s: 写入 .tres 数 == 主表行数" % table_id, str(im.written), str(main_rows))

	# 3. 再导出临时目录，与第一次导出比对
	var ex2 := CsvExporter.export_schema(temp)
	_assert_true("%s: 再导出成功" % table_id, ex2.ok)
	if not ex2.ok:
		return
	for fname in ex1.files.keys():
		_assert_eq("%s: 往返一致 [%s]" % [table_id, fname],
			CsvIO.stringify(ex2.files.get(fname, [])),
			CsvIO.stringify(ex1.files[fname]))

	# 4. 幂等性：对同一份 CSV 再导入一次 → 不应新增文件、应全部"未变"
	var before_count := CsvExporter.list_tres(str(temp["folder"])).size()
	var im2 := CsvImporter.import_schema(temp, TABLES_DIR)
	_assert_true("%s: 二次导入无错误" % table_id, im2.ok and im2.errors.is_empty())
	_assert_eq("%s: 二次导入不新增" % table_id, str(im2.preview.new.size()), "0")
	_assert_eq("%s: 二次导入未变数 == 主表行数" % table_id, str(im2.preview.unchanged.size()), str(main_rows))
	_assert_eq("%s: 二次导入后文件数不变" % table_id,
		str(CsvExporter.list_tres(str(temp["folder"])).size()), str(before_count))

	# 5. 真实目录 dry-run：已存在文件（文件名可能 ≠ id，如塔罗卡）不应被误判为"新增"
	var real_dry := CsvImporter.import_schema(schema, TABLES_DIR, true)
	_assert_true("%s: 真实目录 dry-run 无错误" % table_id, real_dry.ok and real_dry.errors.is_empty())
	_assert_eq("%s: 真实目录 dry-run 不新增" % table_id, str(real_dry.preview.new.size()), "0")


func _test_registry() -> void:
	var out := OUT_ROOT + "reg.gd"
	var r := CsvRegistryGen.generate("res://Data/Enemies/", "id", out)
	_assert_true("注册表生成成功", r.ok)
	_assert_true("注册表项数 > 0", int(r.count) > 0)
	if r.ok:
		var txt := ""
		var f := FileAccess.open(out, FileAccess.READ)
		if f != null:
			txt = f.get_as_text()
			f.close()
		_assert_true("注册表含 deep_one", txt.contains("\"deep_one\""))
		_assert_true("注册表含 ENTRIES", txt.contains("const ENTRIES"))


func _test_codec() -> void:
	# 枚举名 ↔ 索引
	var info := {"name": "target_type", "type": TYPE_INT, "hint": PROPERTY_HINT_ENUM, "hint_string": "NONE,SELF,PLAYER,SINGLE_ENEMY,ALL_ENEMIES"}
	_assert_eq("枚举 PLAYER → 2", str(CsvValueCodec.decode("PLAYER", info).value), "2")
	_assert_eq("枚举 2 → PLAYER", CsvValueCodec.encode(2, info), "PLAYER")
	_assert_true("枚举非法值报错", not CsvValueCodec.decode("XX", info).ok)
	# 布尔
	_assert_eq("TRUE → true", str(CsvValueCodec.decode("TRUE", {"type": TYPE_BOOL}).value), "true")
	_assert_eq("空 → false", str(CsvValueCodec.decode("", {"type": TYPE_BOOL}).value), "false")


# =========================================================
# 辅助
# =========================================================
func _ensure_dir(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)


func _rmrf(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	var d := DirAccess.open(path)
	if d == null:
		return
	d.list_dir_begin()
	var f := d.get_next()
	while f != "":
		if d.current_is_dir():
			if not f.begins_with("."):
				_rmrf(path + f + "/")
		else:
			DirAccess.remove_absolute(path + f)
		f = d.get_next()
	d.list_dir_end()
	DirAccess.remove_absolute(path)


func _assert_eq(label: String, actual: Variant, expected: Variant) -> void:
	if str(actual) == str(expected):
		Log.d("  PASS %s" % label)
		return
	Log.d("  FAIL %s\n       expected=%s\n       actual  =%s" % [label, str(expected), str(actual)])
	_failures += 1


func _assert_true(label: String, cond: bool) -> void:
	if cond:
		Log.d("  PASS %s" % label)
		return
	Log.d("  FAIL %s (期望 true)" % label)
	_failures += 1
