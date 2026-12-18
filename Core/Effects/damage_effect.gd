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
	var damage_type := DamageTypes.normalize(str(params.get("damage_type", DamageTypes.SLASH)))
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
	var tgt_sc: Node = null
	if target_node:
		tgt_sc = _find_component(target_node, "StatusComponent")

	# 1. 加算区：力量 → 弱点/抗力 → 固定减伤
	# 施加者力量（Strength: 每层 +1 伤害）
	if source_node:
		var src_sc := _find_component(source_node, "StatusComponent")
		if src_sc and src_sc.has_method("get_status_stacks"):
			dmg += src_sc.get_status_stacks("strength")
		var src_traits = source_node.get_node_or_null("EnemyTraitComponent")
		if src_traits != null and src_traits.has_method("modify_outgoing_damage"):
			dmg = src_traits.modify_outgoing_damage(dmg, damage_type)

	# 目标弱点/抗力/免疫：在易伤等乘区之前结算
	if tgt_sc and tgt_sc.has_method("modify_incoming_damage"):
		dmg = tgt_sc.modify_incoming_damage(dmg, damage_type)
	if target_node:
		var tgt_traits := _find_component(target_node, "EnemyTraitComponent")
		if tgt_traits != null and tgt_traits.has_method("modify_damage_interaction"):
			dmg = tgt_traits.modify_damage_interaction(dmg, damage_type)

	# 目标固定减伤（如阿瓦隆庇护: 每层 -1 伤害）
	if tgt_sc and tgt_sc.has_method("get_statuses"):
		for status in tgt_sc.get_statuses():
			var reduction: int = status.data.flat_damage_reduction
			if reduction > 0:
				dmg -= reduction * status.current_stacks

	dmg = maxi(dmg, 0)
	if dmg <= 0:
		return 0

	# 2. 乘算区：易伤 → 环境/天气倍率
	if tgt_sc and tgt_sc.has_method("get_status_stacks"):
		if tgt_sc.get_status_stacks("vulnerable") > 0:
			dmg = ceili(float(dmg) * VULNERABLE_MULTIPLIER)

	var env_mult := BattleQuery.environment_damage_multiplier(context, damage_type)
	if not is_equal_approx(env_mult, 1.0):
		dmg = ceili(float(dmg) * env_mult)

	return maxi(dmg, 0)


func _find_component(parent: Node, node_name: String) -> Node:
	return parent.get_node_or_null(node_name)
