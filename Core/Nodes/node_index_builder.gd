class_name NodeIndexBuilder
extends RefCounted

# =========================================================
# 节点索引构建 (Demo 1.9-P6)
# 扫描 Data/Tarot/*/nodes/ 下所有节点 .tres，生成 Generated/node_index.gd
# 供 node_index_cli / node_csv_cli 共用
# =========================================================

const ROOT := "res://Data/Tarot/"
const OUT := "res://Generated/node_index.gd"
const NODE_CSV := preload("res://Core/Nodes/node_csv.gd")
const TYPES: Array[String] = [
	"narrative", "choice", "battle", "shop", "settlement", "card_check",
]


static func build(validate_dag: bool = true) -> Dictionary:
	var report := {"ok": false, "nodes": 0, "path": OUT, "errors": []}
	var paths := _scan_dir(ROOT)
	if paths.is_empty():
		report.errors.append("没有找到任何节点")
		return report
	if validate_dag:
		var node_report: Dictionary = NODE_CSV.import_all(false)
		if not bool(node_report.get("ok", false)):
			for err in node_report.get("errors", []):
				report.errors.append(str(err))
			return report

	var keys := paths.keys()
	keys.sort()
	var lines: Array[String] = [
		"# =========================================================",
		"# AUTO-GENERATED node index - do not edit by hand",
		"# Source: res://Data/Tarot/*/nodes/   key: id",
		"# =========================================================",
		"extends RefCounted",
		"",
		"const PATHS: Dictionary = {",
	]
	for id in keys:
		lines.append("\t\"%s\": \"%s\"," % [str(id), str(paths[id])])
	lines.append("}")
	lines.append("")
	lines.append("static func path_of(id: String) -> String:")
	lines.append("\treturn str(PATHS.get(id, \"\"))")
	lines.append("")
	lines.append("static func all_ids() -> Array:")
	lines.append("\treturn PATHS.keys()")
	lines.append("")

	var f := FileAccess.open(OUT, FileAccess.WRITE)
	if f == null:
		report.errors.append("无法写入: %s" % OUT)
		return report
	f.store_string("\n".join(lines))
	f.close()
	report.nodes = keys.size()
	report.ok = true
	return report


static func _scan_dir(dir_path: String) -> Dictionary:
	var out := {}
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if dir.current_is_dir() and not name.begins_with("."):
			var child := dir_path.path_join(name)
			if name == "nodes":
				_scan_node_files(child, out)
			else:
				var sub := _scan_dir(child)
				for key in sub.keys():
					out[key] = sub[key]
		name = dir.get_next()
	dir.list_dir_end()
	return out


static func _scan_node_files(dir_path: String, out: Dictionary) -> void:
	# 节点目录已按类型分文件夹时，只扫描类型目录，避免旧根目录同名节点重复。
	var typed_dirs: Array[String] = []
	for type in TYPES:
		var typed_path := dir_path.path_join(type)
		if DirAccess.dir_exists_absolute(typed_path):
			typed_dirs.append(typed_path)
	if not typed_dirs.is_empty():
		for typed_path in typed_dirs:
			_scan_flat(typed_path, out)
		return
	_scan_flat(dir_path, out)


static func _scan_flat(dir_path: String, out: Dictionary) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if not dir.current_is_dir() and name.ends_with(".tres"):
			var path := dir_path.path_join(name)
			var text := FileAccess.get_file_as_string(path)
			var re := RegEx.new()
			re.compile("(?m)^id = \"([^\"]+)\"")
			var m := re.search(text)
			if m != null:
				var id := m.get_string(1)
				if out.has(id):
					push_error("[node_index] 重复节点 id: %s" % id)
				else:
					out[id] = path
		name = dir.get_next()
	dir.list_dir_end()
