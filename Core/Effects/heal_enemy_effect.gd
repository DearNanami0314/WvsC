class_name HealEnemyEffect
extends BaseEffect

# =========================================================
# 敌方目标生命回复（通用）
# params：amount；目标走 _resolve_targets（skill / self / enemies_by_id）
# =========================================================


func execute(context: Dictionary) -> void:
	var amount := _param_int(context, "amount", 0)
	if amount <= 0:
		return
	var applied := 0
	for target in _resolve_targets(context):
		if not (target is Node):
			continue
		var life = (target as Node).get_node_or_null("LifeComponent")
		if life == null or not life.has_method("heal") or life.is_dead():
			continue
		var healed: int = life.heal(amount)
		applied += 1
		_append_log("敌方治疗：%s +%d HP" % [(target as Node).name, healed], "HEAL")
	_append_log("敌方治疗完成：amount=%d, targets=%d" % [amount, applied])
