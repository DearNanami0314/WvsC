class_name BuffDrawEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 强化摸牌数效果 (Demo 0.6)
# 职责：提高玩家每回合摸牌数
# 当前实现：直接修改 PlayerController.cards_per_turn
# 依赖：context.player_controller
# =========================================================


func execute(context: Dictionary) -> void:
	var amount: int = int(params.get("amount", 0))
	var player_controller = _get_player_controller(context)

	if player_controller == null:
		_append_log("强化摸牌效果跳过：缺少 player_controller")
		return

	if not _has_property(player_controller, "cards_per_turn"):
		_append_log("强化摸牌效果跳过：player_controller 无 cards_per_turn")
		return

	var current_cards_per_turn = int(player_controller.get("cards_per_turn"))
	player_controller.set("cards_per_turn", current_cards_per_turn + amount)
	_append_log("强化摸牌效果：cards_per_turn +%d => %d" % [amount, int(player_controller.get("cards_per_turn"))])
