@tool
extends EditorPlugin

# =========================================================
# CSV ↔ .tres 批量配置 · 编辑器插件（内置入口）
# 底部面板：导入 / 导出 / 生成注册表 + 日志
# CSV 目录默认 res://Design/Tables/（可在面板修改）
# =========================================================

const TABLES_DIR := "res://Design/Tables/"

var _panel: Control = null
var _log: RichTextLabel = null
var _tables_edit: LineEdit = null
var _dry_check: CheckBox = null


func _enter_tree() -> void:
	_panel = _build_panel()
	add_control_to_bottom_panel(_panel, "CSV ↔ TRES")


func _exit_tree() -> void:
	if _panel != null:
		remove_control_from_bottom_panel(_panel)
		_panel.queue_free()
		_panel = null


# =========================================================
# 面板构建
# =========================================================

func _build_panel() -> Control:
	var root := VBoxContainer.new()
	root.name = "CsvTresPanel"

	var row := HBoxContainer.new()
	root.add_child(row)

	var tables_label := Label.new()
	tables_label.text = "CSV 目录:"
	row.add_child(tables_label)

	_tables_edit = LineEdit.new()
	_tables_edit.text = TABLES_DIR
	_tables_edit.custom_minimum_size = Vector2(320, 0)
	row.add_child(_tables_edit)

	_dry_check = CheckBox.new()
	_dry_check.text = "Dry-run（只预览不写盘）"
	row.add_child(_dry_check)

	var btn_export := Button.new()
	btn_export.text = "导出 .tres → CSV"
	btn_export.pressed.connect(_on_export)
	row.add_child(btn_export)

	var btn_import := Button.new()
	btn_import.text = "导入 CSV → .tres"
	btn_import.pressed.connect(_on_import)
	row.add_child(btn_import)

	var btn_reg := Button.new()
	btn_reg.text = "生成注册表"
	btn_reg.pressed.connect(_on_registry)
	row.add_child(btn_reg)

	_log = RichTextLabel.new()
	_log.custom_minimum_size = Vector2(0, 160)
	_log.scroll_following = true
	root.add_child(_log)

	_log_msg("就绪。CSV 目录: %s" % TABLES_DIR)
	return root


# =========================================================
# 按钮回调
# =========================================================

func _on_export() -> void:
	var dir := _tables_edit.text.strip_edges()
	_ensure_dir(dir)
	var total := 0
	for table_id in CsvSchema.all().keys():
		var schema := CsvSchema.get_schema(table_id)
		var r := CsvExporter.export_schema(schema)
		if not r.ok:
			_log_msg("✗ 导出 %s 失败: %s" % [table_id, r.error])
			continue
		var write_failed := false
		for fname in r.files.keys():
			if not CsvIO.write_file(_join(dir, str(fname)), r.files[fname]):
				write_failed = true
				_log_msg("✗ 导出 %s 写入失败: %s" % [table_id, str(fname)])
		if write_failed:
			continue
		total += r.files.size()
		_log_msg("✓ 导出 %s → %d 文件" % [table_id, r.files.size()])
	_scan()
	_log_msg("导出完成，共 %d 个 CSV。" % total)


func _on_import() -> void:
	var dir := _tables_edit.text.strip_edges()
	var dry: bool = _dry_check.button_pressed
	var ok := true
	for table_id in CsvSchema.all().keys():
		var schema := CsvSchema.get_schema(table_id)
		var r := CsvImporter.import_schema(schema, dir, dry)
		if not r.errors.is_empty():
			ok = false
			_log_msg("✗ 导入 %s 校验失败:" % table_id)
			for e in r.errors:
				_log_msg("   - %s" % e)
			continue
		var pv: Dictionary = r.preview
		_log_msg("✓ %s%s: 新增 %d / 修改 %d / 未变 %d / 删除 %d" % [
			table_id, "（dry-run）" if dry else "",
			pv.new.size(), pv.changed.size(), pv.unchanged.size(), pv.orphans.size()])
	if ok and not dry:
		_on_registry()
		_scan()


func _on_registry() -> void:
	var r := CsvRegistryGen.generate_all()
	for item in r.results:
		var res: Dictionary = item.result
		var spec: Dictionary = item.spec
		if res.ok:
			_log_msg("✓ 注册表 %s ← %d 项" % [spec.out, res.count])
		else:
			_log_msg("✗ 注册表失败 %s" % spec.out)


# =========================================================
# 辅助
# =========================================================

func _log_msg(msg: String) -> void:
	print("[CSV↔TRES] ", msg)
	if _log != null:
		_log.append_text(msg + "\n")


func _ensure_dir(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)


func _join(dir: String, file: String) -> String:
	return (dir + file) if dir.ends_with("/") else (dir + "/" + file)


func _scan() -> void:
	var fs := EditorInterface.get_resource_filesystem()
	if fs != null:
		fs.scan()
