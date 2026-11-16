class_name PlayerDamageEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 玩家受击效果 (Demo 1.4 怪物牌型机制)
# 职责：怪物技能对玩家造成伤害时，走玩家"三选一弃牌"受伤流程
#   - 通过 await BattleAPI.player_take_damage_async() 委托
#   - 区别于 DamageEffect（走 deal_damage → PlayerLifeComponent 非交互兜底）
# params:
#   - amount: int   # 伤害值
# =========================================================


func execute(context: Dictionary) -> void:
	var amount: int = int(params.get("amount", 0))
	if amount <= 0:
		return
	var source := _get_source_label(context)
	var damage_type := DamageTypes.normalize(str(params.get("damage_type", DamageTypes.SLASH)))
	var targets: Array = context.get("targets", [])
	var applied := 0
	for target in targets:
		if not (target is Node):
			continue
		# 玩家受伤是交互式协程，需 await
		await BattleAPI.player_take_damage_async(source, amount, damage_type)
		applied += 1
	_append_log("玩家受击效果：amount=%d, applied=%d, source=%s, type=%s" % [amount, applied, source, damage_type], "DAMAGE")
