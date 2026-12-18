extends Node

# =========================================================
# CSV ↔ .tres 命令行工具（CI / headless 入口）
# 用法：
#   godot --headless --path . res://tools/csv_cli.tscn -- export all
#   godot --headless --path . res://tools/csv_cli.tscn -- export enemies
#   godot --headless --path . res://tools/csv_cli.tscn -- import all --dry
#   godot --headless --path . res://tools/csv_cli.tscn -- registry
# 说明：--tables <dir> 指定 CSV 目录（默认 res://Design/Tables/）
# 退出码：0=成功，1=失败（校验错误 / 未知命令）
# =========================================================

const DEFAULT_TABLES_DIR := "res://Design/Tables/"

var _tables_dir := DEFAULT_TABLES_DIR
var _dry := false


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var cmd := args[0] if args.size() > 0 else ""
	var target := args[1] if args.size() > 1 else "all"
	for i in range(args.size()):
		if args[i] == "--tables" and i + 1 < args.size():
			_tables_dir = args[i + 1]
		elif args[i] == "--dry":
			_dry = true

	match cmd:
		"export":
			quit_code(_cmd_export(target))
		"import":
			quit_code(_cmd_import(target))
		"registry":
			quit_code(_cmd_registry())
		_:
			print("[CSV] 未知命令: '%s'（可用: export / import / registry）" % cmd)
			print("[CSV] 例: -- export all | -- import enemies --dry | -- registry")
			quit_code(1)


# =========================================================
# 命令
# =========================================================

func _cmd_export(target: String) -> int:
	var ok := true
	for id in _targets(target):
		var schema := CsvSchema.get_schema(id)
		if schema.is_empty():
			print("[CSV] 未知表: %s" % id)
			ok = false
			continue
		var r := CsvExporter.export_schema(schema)
		if not r.ok:
			print("[CSV] 导出失败 %s: %s" % [id, r.error])
			ok = false
			continue
		_ensure_dir(_tables_dir)
		var write_failed := false
		for fname in r.files.keys():
			if not CsvIO.write_file(_join(_tables_dir, fname), r.files[fname]):
				print("[CSV] 导出 %s 写入失败: %s" % [id, fname])
				write_failed = true
		if write_failed:
			ok = false
			continue
		var main_csv: String = str(schema.get("csv", ""))
		var main_arr: Array = r.files.get(main_csv, [])
		var main_rows: int = maxi(main_arr.size() - 1, 0)
		print("[CSV] 导出 %s → %d 个文件（主表 %d 行）" % [id, r.files.size(), main_rows])
	return 0 if ok else 1


func _cmd_import(target: String) -> int:
	var ok := true
	for id in _targets(target):
		var schema := CsvSchema.get_schema(id)
		if schema.is_empty():
			print("[CSV] 未知表: %s" % id)
			ok = false
			continue
		var r := CsvImporter.import_schema(schema, _tables_dir, _dry)
		if not r.errors.is_empty():
			print("[CSV] 导入 %s 校验失败:" % id)
			for e in r.errors:
				print("   - %s" % e)
			ok = false
			continue
		var pv: Dictionary = r.preview
		print("[CSV] 导入 %s%s: 新增 %d / 修改 %d / 未变 %d / 删除 %d" % [
			id, "（dry-run）" if _dry else "",
			pv.new.size(), pv.changed.size(), pv.unchanged.size(), pv.orphans.size()
		])
		for ch in r.changes:
			print("   ~ %s.%s: %s → %s" % [ch.file, ch.field, ch.old, ch.new])
	if ok and not _dry:
		_cmd_registry()
	return 0 if ok else 1


func _cmd_registry() -> int:
	var r := CsvRegistryGen.generate_all()
	for item in r.results:
		var spec: Dictionary = item.spec
		var res: Dictionary = item.result
		if res.ok:
			print("[CSV] 注册表 %s ← %d 项" % [spec.out, res.count])
		else:
			print("[CSV] 注册表失败 %s: %s" % [spec.out, res.error])
	return 0 if r.ok else 1


# =========================================================
# 辅助
# =========================================================

func _targets(target: String) -> Array:
	if target == "all" or target.is_empty():
		return CsvSchema.all().keys()
	return [target]


func _ensure_dir(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)


func _join(dir: String, file: String) -> String:
	return (dir + file) if dir.ends_with("/") else (dir + "/" + file)


func quit_code(code: int) -> void:
	if code == 0:
		preload("res://Core/Debug/headless_exit.gd").success()
	else:
		get_tree().quit(code)
