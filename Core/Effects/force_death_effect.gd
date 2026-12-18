class_name ForceDeathEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 强制死亡效果 (Demo 1.8-P1)
# 职责：无视 HP 与护盾，直接让目标 LifeComponent 进入死亡
# 用途：亡魂(undying_spirit)状态消散时结算
# =========================================================


func execute(context: Dictionary) -> void:
	var targets: Array = context.get("targets", [])
	var applied := 0
	for target in targets:
		if not (target is Node):
			continue
		var life = (target as Node).get_node_or_null("LifeComponent")
		if life != null and life.has_method("force_death"):
			life.force_death()
			applied += 1
	_append_log("强制死亡：applied=%d" % applied)
