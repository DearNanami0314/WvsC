class_name DotDamageEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# DoT 伤害效果 (Demo 1.0)
# 职责：中毒/燃烧/流血等持续伤害的合并结算效果
#
# 与 DamageEffect 的区别：
#   - 跳过 Strength/Vulnerable/flat_damage_reduction 等攻击伤害修正
#   - 无视护甲（直接扣 HP）
#   - 一次按 stacks 倍乘 amount 的合并伤害，而非每层独立结算
#   - emit damage_dealt 时 damage_type = "poison"/"burn"/"bleed"
#     让嗜血护符等"攻击伤害"被动过滤掉 DoT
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

	var damage_type: String = str(params.get("damage_type", "poison"))
	var targets: Array = context.get("targets", [])
	var source := _get_source_label(context)
	var applied := 0

	for target in targets:
		if not (target is Node):
			continue
		# DoT 无视护甲、不走 Strength/Vulnerable/flat_reduction 修正
		BattleAPI.deal_damage_ignore_block(source, target as Node, total, damage_type)
		applied += 1
		var target_name: String = (target as Node).name if target else "?"
		Log.s("DoT %d → %s (type=%s, stacks=%d)" % [total, target_name, damage_type, stacks], "DAMAGE")

	_append_log("DoT效果：base=%d, stacks=%d, total=%d, applied=%d, type=%s" % [base_amount, stacks, total, applied, damage_type])