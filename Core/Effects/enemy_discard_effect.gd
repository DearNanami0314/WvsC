class_name EnemyDiscardEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 敌方威势弃牌（弃掉敌方本回合抽出的手牌，并重算计划）
# params:
#   amount: int        默认 1
#   random: bool       默认 false（从最前面弃）
#   target: String     "skill"(默认) / "all_enemies"
# =========================================================


func execute(context: Dictionary) -> void:
	var amount := _param_int(context, "amount", 1)
	var random := bool(params.get("random", false))
	var targets := _resolve_targets(context)

	var total := 0
	for t in targets:
		var ctrl = _enemy_controller_of(t)
		if ctrl != null:
			if ctrl.has_method("discard_might"):
				total += await ctrl.discard_might(amount, random)
			elif ctrl.has_method("discard_planned"):
				total += await ctrl.discard_planned(amount, random)

	_append_log("敌方弃威势: %d 张（amount=%d）" % [total, amount])


## 目标可能是 EnemyController，也可能是 Enemy_N 节点
func _enemy_controller_of(target):
	if target == null:
		return null
	if target.has_method("discard_might"):
		return target
	if target.has_method("discard_planned"):
		return target
	if target is Node:
		var ctrl = (target as Node).get_node_or_null("EnemyController")
		if ctrl != null:
			return ctrl
		var parent = (target as Node).get_parent()
		if parent != null:
			return parent.get_node_or_null("EnemyController")
	return null
