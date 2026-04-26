class_name DrawEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 抽牌效果
# 职责：令玩家额外抽 amount 张牌
# 依赖：context.player_controller
# =========================================================


func execute(_targets: Array, context: Dictionary = {}) -> void:
	var player_controller = _get_player_controller(context)
	if player_controller == null or not player_controller.has_method("draw_cards"):
		_append_log("抽牌效果跳过：缺少 player_controller.draw_cards()")
		return

	player_controller.draw_cards(amount)
	_append_log("抽牌效果：draw=%d" % amount)
