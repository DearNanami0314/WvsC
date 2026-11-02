class_name ExecuteEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 即死效果 (Demo 1.6)
# 职责：把目标"斩杀"——无视护甲与闪避，直接扣除其全部当前生命
# params: 无（是否触发由外部 ConditionalEffect 的条件决定）
# 委托：走 BattleAPI.instant_kill()，不直接改世界状态
# 注意：
#   - 仅对拥有 LifeComponent 的目标有效（敌人）；玩家"生命"由牌堆系统承载，
#     不对玩家使用即死
#   - 无视 divine_shield（闪避）；伤害类型 "execute"，不触发荆棘/嗜血等
#     （它们仅响应 physical）
# =========================================================


func execute(context: Dictionary) -> void:
	var targets: Array = context.get("targets", [])
	var source := _get_source_label(context)
	var applied := 0

	for target in targets:
		if not (target is Node):
			continue
		if BattleAPI.instant_kill(source, target as Node) > 0:
			applied += 1
			_append_log("即死：%s 被斩杀" % (target as Node).name, "DAMAGE")

	_append_log("即死效果：applied=%d" % applied)
