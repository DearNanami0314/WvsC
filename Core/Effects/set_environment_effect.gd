class_name SetEnvironmentEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 设置天气 / 场地效果 (Demo 1.7.3)
# params:
#   environment_id : String
#   duration       : int（-2 = 用 EnvironmentData.default_duration）
#   mode           : replace / refresh / extend
#   source         : String（日志用）
#
# 环境类型由 EnvironmentData.kind 决定，所以 set_weather / set_field
# 可以共用同一脚本。
# =========================================================


func execute(context: Dictionary) -> void:
	var id := str(params.get("environment_id", "")).strip_edges()
	var data := EnvironmentLibrary.get_entry(id)
	if data == null:
		_append_log("设置环境跳过：未知 id '%s'" % id, "SYSTEM")
		return

	var duration := int(params.get("duration", -2))
	var mode := str(params.get("mode", "replace"))
	var source := str(params.get("source", "effect"))

	var bc = context.get("battle_controller")
	if bc != null:
		var be = bc.get("battle_environment")
		if be != null:
			be.set_environment(data.kind, id, duration, mode, source)
			return

	if RunManager.run_state != null:
		RunManager.run_state.set_environment(data.kind, id, duration, mode, source)
	else:
		_append_log("设置环境跳过：无战斗环境且无活跃周目", "SYSTEM")
