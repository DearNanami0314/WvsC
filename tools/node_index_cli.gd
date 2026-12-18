extends Node

# =========================================================
# 节点索引生成器 (Demo 1.9-P6)
# 扫描 Data/Tarot/*/nodes/ 下所有节点 .tres，生成 Generated/node_index.gd
# 用法：
#   godot --headless --path . res://tools/node_index_cli.tscn
# =========================================================

const NodeIndexBuilderScript := preload("res://Core/Nodes/node_index_builder.gd")


func _ready() -> void:
	var report: Dictionary = NodeIndexBuilderScript.build(true)
	if not bool(report.get("ok", false)):
		for err in report.get("errors", []):
			push_error("[node_index] " + str(err))
		get_tree().quit(1)
		return
	Log.d("[node_index] 生成 %d 个节点 → %s" % [int(report.get("nodes", 0)), str(report.get("path", ""))])
	get_tree().quit(0)
