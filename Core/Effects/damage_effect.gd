class_name DamageEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 伤害效果 (Demo 0.9)
# 职责：内部计算修正值后，通过 BattleAPI.deal_damage() 造成伤害
# 修正阶段：
#   1. caster StatusComponent → Strength 等增伤状态
#   2. target StatusComponent → Vulnerable 等易伤状态
# =========================================================

const VULNERABLE_MULTIPLIER := 1.5


func execute(context: Dictionary) -> void:
	var amount: int = _param_int(context, "amount", 0)
	var targets: Array = _resolve_targets(context)
	var source := _get_source_label(context)
	var damage_type := str(params.get("damage_type", "physical"))
	var ignore_block: bool = bool(params.get("ignore_block", false))
	var source_node: Node = context.get("source_node") as Node
	# 腐蚀惩罚：效果减半
	var corruption_penalty: bool = bool(context.get("corruption_penalty", false))
	if corruption_penalty:
		amount = ceili(float(amount) * 0.5)
	# 全局加成（♠J 持有效果）
	var char_stats = context.get("character_stats")
	if char_stats and char_stats.bonus_damage > 0:
		amount += char_stats.bonus_damage
	var applied := 0

	for target in targets:
		if not (target is Node):
			continue

		var final_dmg := _calc_final_damage(amount, source_node, target as Node, damage_type, context)
		if ignore_block:
			BattleAPI.deal_damage_ignore_block(source, target as Node, final_dmg, damage_type)
		else:
			BattleAPI.deal_damage(source, target as Node, final_dmg, damage_type)
		applied += 1
		# 简易日志：伤害结算 — 玩家视角关键事件
		var target_name: String = (target as Node).name if target else "?"
		Log.s("伤害 %d → %s（source=%s）" % [final_dmg, target_name, source], "DAMAGE")

	_append_log("伤害效果：amount=%d, applied=%d, source=%s, ignore_block=%s" % [amount, applied, source, str(ignore_block)])


func _calc_final_damage(base: int, source_node: Node, target_node: Node,
		damage_type: String, context: Dictionary) -> int:
	var dmg := base

	# 施法者修正（Strength: 每层 +1 伤害）
	if source_node:
		var src_sc := _find_component(source_node, "StatusComponent")
		if src_sc and src_sc.has_method("get_status_stacks"):
			dmg += src_sc.get_status_stacks("strength")

	# 目标修正（Vulnerable: 伤害 ×1.5）
	if target_node:
		var tgt_sc := _find_component(target_node, "StatusComponent")
		if tgt_sc and tgt_sc.has_method("get_status_stacks"):
			if tgt_sc.get_status_stacks("vulnerable") > 0:
				dmg = ceili(float(dmg) * VULNERABLE_MULTIPLIER)

	# 目标减伤（如阿瓦隆庇护: 每层 -1 伤害）
	if target_node:
		var tgt_sc := _find_component(target_node, "StatusComponent")
		if tgt_sc and tgt_sc.has_method("get_statuses"):
			for status in tgt_sc.get_statuses():
				var reduction: int = status.data.flat_damage_reduction
				if reduction > 0:
					dmg -= reduction * status.current_stacks

	# 天气/场地伤害倍率
	var env_mult := BattleQuery.environment_damage_multiplier(context, damage_type)
	if not is_equal_approx(env_mult, 1.0):
		dmg = ceili(float(dmg) * env_mult)

	return maxi(dmg, 0)


func _find_component(parent: Node, node_name: String) -> Node:
	return parent.get_node_or_null(node_name)
