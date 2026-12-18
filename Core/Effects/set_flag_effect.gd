class_name SetFlagEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 设置角色标记效果 (Demo 1.9-P6)
# params:
#   flag  : String
#   value : int（默认 1）
#   mode  : set（默认）/ add
# =========================================================


func execute(context: Dictionary) -> void:
	var flag := str(params.get("flag", "")).strip_edges()
	if flag.is_empty():
		_append_log("set_flag 跳过：flag 为空", "SYSTEM")
		return
	var value := int(params.get("value", 1))
	var mode := str(params.get("mode", "set")).to_lower()
	var stats = context.get("character_stats")
	if stats == null or not stats.has_method("set_flag"):
		_append_log("set_flag 跳过：无 character_stats", "SYSTEM")
		return
	if mode == "add":
		stats.set_flag(flag, stats.get_flag(flag) + value)
	else:
		stats.set_flag(flag, value)
	_append_log("标记 %s = %d" % [flag, stats.get_flag(flag)], "SYSTEM")
