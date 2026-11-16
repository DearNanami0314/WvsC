class_name HealEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 治疗效果 — 牌堆即生命 (Demo 0.6)
# 职责：通过 BattleAPI.heal() 将弃牌堆底部的牌移回就绪牌堆
# 被动治疗加成由 passive_bonus 效果写入 CharacterStats.bonus_heal
# =========================================================


func execute(context: Dictionary) -> void:
	if _skip_if_not_battle_start(context):
		return
	var amount: int = _param_int(context, "amount", 0)
	# 腐蚀惩罚：效果减半
	var corruption_penalty: bool = bool(context.get("corruption_penalty", false))
	if corruption_penalty:
		amount = ceili(float(amount) * 0.5)
	# 全局被动加成（来自牌库中的 passive_bonus 效果）
	var char_stats = context.get("character_stats")
	if char_stats and char_stats.bonus_heal > 0:
		amount += char_stats.bonus_heal
	amount += BattleQuery.environment_bonus(context, "heal_bonus")
	amount = maxi(amount, 0)
	BattleAPI.heal(amount, context)
