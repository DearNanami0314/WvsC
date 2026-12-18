class_name AdjustTimeBarEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 时间轴影响效果 (Demo 1.8-P3)
# 职责：玩家效果影响整条共享时间轴（所有 token）
# params：
#   mode   : advance（默认）/ delay / pause / reset
#   amount : advance/delay 的格数，或 pause 的轮数
# =========================================================


func execute(context: Dictionary) -> void:
	var pc = context.get("player_controller")
	var battle = pc.get_parent() if pc != null else null
	var axis = battle.get("time_axis") if battle != null else null
	if axis == null:
		_append_log("时间轴效果跳过：没有共享时间轴", "SYSTEM")
		return

	var mode := str(params.get("mode", "advance")).strip_edges().to_lower()
	var amount := _param_int(context, "amount", 1)
	if amount <= 0:
		amount = 1

	match mode:
		"delay":
			axis.delay_all(amount)
		"pause":
			axis.pause(amount)
		"reset":
			axis.reset_all()
		_:
			axis.advance(amount, "player_effect")

	_append_log("时间轴影响：%s %d" % [mode, amount], "SKILL")
