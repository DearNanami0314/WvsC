class_name ForEachEnemyEffect
extends BaseEffect

# =========================================================
# 遍历指定 id 的存活敌人，对每个敌人以 targets=[该敌人] 执行 body_effects
# params（extra_params）：enemy_id
# 子效果通过 parent/slot=body 挂在 CSV 里
# =========================================================


func execute(context: Dictionary) -> void:
	var enemy_id := str(params.get("enemy_id", ""))
	var enemies := BattleQuery.enemies_by_id(context, enemy_id)
	if enemies.is_empty():
		return
	var stack := ControlFlowUtil.get_stack(context)
	if stack == null:
		_append_log("遍历敌人跳过：无 effect_stack", "SYSTEM")
		return
	var depth := int(context.get("_cf_depth", 0))
	if depth >= ControlFlowUtil.MAX_CONTROL_FLOW_DEPTH:
		_append_log("遍历敌人超过嵌套上限，中断", "SYSTEM")
		return
	var effects := ControlFlowUtil.build_effects(params.get("body_effects", []))
	if effects.is_empty():
		return
	var child_ctx := context.duplicate()
	child_ctx["_cf_depth"] = depth + 1
	for i in range(enemies.size() - 1, -1, -1):
		var per_ctx := child_ctx.duplicate()
		per_ctx["targets"] = [enemies[i]]
		ControlFlowUtil.push_reversed(stack, effects, per_ctx)
	_append_log("遍历敌人 %s：%d 个" % [enemy_id, enemies.size()])
