class_name HealEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 治疗效果 — 牌堆即生命 (Demo 0.6)
# 职责：通过 BattleAPI.heal() 将弃牌堆底部的牌移回就绪牌堆
# =========================================================


func execute(context: Dictionary) -> void:
	var amount: int = int(params.get("amount", 0))
	BattleAPI.heal(amount, context)
