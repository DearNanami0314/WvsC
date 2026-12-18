extends Node

# =========================================================
# 节点 CSV 工具 (Demo 1.9-P6)
#
# 用法：
#   godot --headless --path . res://tools/node_csv_cli.tscn -- export
#   godot --headless --path . res://tools/node_csv_cli.tscn -- import
#   godot --headless --path . res://tools/node_csv_cli.tscn -- import --apply
#
# 说明：
#   - export 会按 stage/type 写出 CSV
#   - import 默认 dry-run，只构建并校验；--apply 才写入 .tres
#   - import --apply 成功后会重新生成 Generated/node_index.gd
# =========================================================

const NodeCsvScript := preload("res://Core/Nodes/node_csv.gd")
const NodeIndexBuilderScript := preload("res://Core/Nodes/node_index_builder.gd")


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var cmd := "export"
	var apply := false
	for a in args:
		if a == "import" or a == "export":
			cmd = a
		elif a == "--apply":
			apply = true

	var report: Dictionary
	if cmd == "import":
		report = NodeCsvScript.import_all(apply)
		Log.d("[node_csv] import ok=%s nodes=%d written=%d orphans=%d" % [
			str(report.ok), int(report.nodes), int(report.written), int(report.orphans),
		])
		if apply and bool(report.get("ok", false)):
			var index_report: Dictionary = NodeIndexBuilderScript.build(false)
			if bool(index_report.get("ok", false)):
				Log.d("[node_csv] 索引已更新：%d 个节点 → %s" % [
					int(index_report.nodes), str(index_report.path),
				])
			else:
				for err in index_report.get("errors", []):
					report.errors.append("索引生成失败: " + str(err))
				report.ok = false
	else:
		report = NodeCsvScript.export_all()
		Log.d("[node_csv] export ok=%s nodes=%d files=%d" % [
			str(report.ok), int(report.nodes), int(report.files),
		])

	for e in report.get("errors", []):
		push_error("[node_csv] " + str(e))
	get_tree().quit(0 if bool(report.get("ok", false)) else 1)
