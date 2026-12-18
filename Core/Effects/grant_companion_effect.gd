class_name GrantCompanionEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 获得随从效果 (Demo 1.8-P5)
# 职责：把指定随从加入角色随从栏（受 CharacterStats.max_companions 限制）
# 用法：
#   ConfiguredEffect.effect_script_path = "res://Core/Effects/grant_companion_effect.gd"
#   params = {"companion_id": "village_guard"}
# 可在事件、塔罗、奖励等任意效果序列中使用；战斗内获得会立即刷新立绘。
# =========================================================

const COMPANION_SERVICE := preload("res://Core/Companions/companion_service.gd")


func execute(context: Dictionary) -> void:
	var companion_id := str(params.get("companion_id", "")).strip_edges()
	if companion_id.is_empty():
		_append_log("获得随从失败：未配置 companion_id", "COMPANION")
		return

	var stats = context.get("character_stats")
	if stats == null:
		var pc = context.get("player_controller")
		if pc != null:
			stats = pc.get("character_stats")

	var result: Dictionary = COMPANION_SERVICE.grant(stats, companion_id)
	_append_log(str(result.get("message", "")), "COMPANION")
	Log.d("[GrantCompanionEffect] %s" % str(result.get("message", "")))
