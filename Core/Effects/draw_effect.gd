class_name DrawEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 抽牌效果 (Demo 0.6)
# 职责：通过 BattleAPI.draw_cards() 令玩家额外抽牌
# =========================================================


func execute(context: Dictionary) -> void:
	if _skip_if_not_battle_start(context):
		return
	var amount: int = _param_int(context, "amount", 0)
	amount += BattleQuery.environment_bonus(context, "draw_bonus")
	amount = maxi(amount, 0)
	if amount > 0:
		BattleAPI.draw_cards(amount, context)
