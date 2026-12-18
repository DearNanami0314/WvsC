class_name DotDamageEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# DoT 伤害效果 (Demo 1.0)
# 职责：中毒/灼烧/冷冻等持续伤害的合并结算效果
#
# 与 DamageEffect 的区别：
#   - 跳过 Strength/Vulnerable/flat_damage_reduction 等攻击伤害修正
#   - 无视护甲（直接扣 HP）
#   - 一次按 stacks 倍乘 amount 的合并伤害，而非每层独立结算
#   - 仍然应用弱点 / 抗力 / 免疫
#   - emit damage_dealt 时 damage_type = "poison"/"burn"/"freeze"
#     让嗜血护符等"物理攻击"被动过滤掉 DoT
#
# 配合 StatusComponent._on_periodic_event 的 DoT 合并路径：
#   PERIODIC 触发器若所有 effects 都是 DotDamageEffect，
#   则只压 1 个实例（而非每 stack 一个），context.status_stacks 作 stacks 倍率
# =========================================================


func execute(context: Dictionary) -> void:
	var base_amount: int = int(params.get("amount", 0))
	var stacks: int = int(context.get("status_stacks", 1))
	stacks = maxi(stacks, 1)
	# 合并伤害 = 基础值 × 层数（5 层中毒 amount=1 → 5 点）
	var total := base_amount * stacks

	var damage_type: String = DamageTypes.normalize(str(params.get("damage_type", DamageTypes.POISON)))
	var targets: Array = context.get("targets", [])
	var source := _get_source_label(context)
	var applied := 0

	for target in targets:
		if not (target is Node):
			continue
		# DoT 不加护甲、不吃 Strength/Vulnerable/flat_reduction 修正
		# 但弱点 / 抗力 / 免疫属于伤害类型交互，必须生效
		var final_total := total
		var tgt_sc := _find_status_component(target as Node)
		if tgt_sc and tgt_sc.has_method("modify_incoming_damage"):
			final_total = tgt_sc.modify_incoming_damage(total, damage_type)
		var tgt_traits := _find_trait_component(target as Node)
		if tgt_traits != null and tgt_traits.has_method("modify_damage_interaction"):
			final_total = tgt_traits.modify_damage_interaction(final_total, damage_type)
		if final_total <= 0:
			Log.s("DoT 被免疫/抗性抵消 → %s (type=%s, stacks=%d)" % [(target as Node).name, damage_type, stacks], "DAMAGE")
			continue
		BattleAPI.deal_damage_ignore_block(source, target as Node, final_total, damage_type)
		applied += 1
		var target_name: String = (target as Node).name if target else "?"
		Log.s("DoT %d → %s (type=%s, stacks=%d)" % [final_total, target_name, damage_type, stacks], "DAMAGE")

	_append_log("DoT效果：base=%d, stacks=%d, total=%d, applied=%d, type=%s" % [base_amount, stacks, total, applied, damage_type])


func _find_status_component(target: Node) -> Node:
	return _find_component_on_target(target, "StatusComponent")


func _find_trait_component(target: Node) -> Node:
	return _find_component_on_target(target, "EnemyTraitComponent")


func _find_component_on_target(target: Node, node_name: String) -> Node:
	if target == null:
		return null
	if target.has_node(node_name):
		return target.get_node(node_name)
	var parent := target.get_parent()
	if parent and parent.has_node(node_name):
		return parent.get_node(node_name)
	return null
