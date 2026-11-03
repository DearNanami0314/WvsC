class_name PassiveBonusEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 牌库被动加成效果 (Demo 1.7)
# 职责：在 hold_sequence 中为角色累加被动属性
#   - bonus_damage: 造成的伤害 +N
#   - bonus_heal:   治疗量 +N
#   - discard_retain: 弃牌阶段手牌上限 +N
#
# 使用方：BattleController.refresh_hold_effects()
#   每次刷新先归零，再按当前生效牌库重新执行所有 hold 效果，
#   所以本效果是"重算"而不是"永久累加"。
# =========================================================


func execute(context: Dictionary) -> void:
	var cs = context.get("character_stats")
	if cs == null:
		return

	var dmg: int = int(params.get("bonus_damage", 0))
	var heal: int = int(params.get("bonus_heal", 0))
	var retain: int = int(params.get("discard_retain", 0))

	cs.bonus_damage += dmg
	cs.bonus_heal += heal
	cs.passive_discard_retain += retain

	if dmg != 0 or heal != 0 or retain != 0:
		_append_log("被动加成: dmg+%d, heal+%d, retain+%d" % [dmg, heal, retain], "GENERAL")
