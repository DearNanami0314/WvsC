class_name DamageLowestEnemyChainEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 凋零：对生命值最低的敌人造成伤害；若其死亡，对下一个最低的继续，伤害递增
# params:
#   base_damage: int   默认 4
#   increment: int     每次连锁 +1，默认 1
#   max_chain: int     安全上限，默认 10
#   damage_type: String 默认 physical
# 说明：动态选目标必须和"造成伤害"放在同一个 effect 里 —— EffectStack 每次 push
#       都会 duplicate context，改 context.targets 无法传给后续效果。
# =========================================================


func execute(context: Dictionary) -> void:
	var dmg := _param_int(context, "base_damage", 4)
	var inc := _param_int(context, "increment", 1)
	var max_chain := _param_int(context, "max_chain", 10)
	var damage_type := DamageTypes.normalize(str(params.get("damage_type", DamageTypes.SLASH)))
	var hits := 0

	for _i in range(max_chain):
		var target = _lowest_alive(context)
		if target == null:
			break

		var de := DamageEffect.new()
		de.setup({"amount": dmg, "damage_type": damage_type})
		var child := context.duplicate()
		child["targets"] = [target]
		de.execute(child)

		hits += 1
		if not BattleQuery.is_dead(target):
			break
		dmg += inc

	_append_log("凋零：命中 %d 次" % hits, "SKILL")


func _lowest_alive(context: Dictionary):
	var best = null
	var best_hp := 2147483647
	for e in BattleQuery.enemy_nodes(context):
		if BattleQuery.is_dead(e):
			continue
		var v := BattleQuery.hp(e)
		if v < best_hp:
			best_hp = v
			best = e
	return best
