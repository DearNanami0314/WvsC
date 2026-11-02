class_name RepeatUntilEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 循环效果 (Demo 1.6) —— while 语义
# 职责：每轮先判 stop_condition；成立即停（含第一轮，可为 0 次执行）
# params:
#   "repeat_effects": Array[ConfiguredEffect]
#   "stop_condition": String          （成立即停；空则仅靠 max_repeats 终止）
#   "max_repeats": int                （安全上限，默认 50）
# 约定：
#   - 无状态：同一实例会被反复压栈（trampoline），状态只走 context.repeat_count
#   - 迭代不是嵌套：next_self 保持 _cf_depth 不变，循环体 depth + 1
#   - 想做"首次必执行"(do-while)：用 SequenceEffect([本体, RepeatUntilEffect(...)])
# =========================================================


func execute(context: Dictionary) -> void:
	var stack := ControlFlowUtil.get_stack(context)
	if stack == null:
		_append_log("循环效果跳过：无 effect_stack", "SYSTEM")
		return

	# 每个循环实例独立计数（嵌套循环不会串到外层的 repeat_count）
	var counts: Dictionary = context.get("_loop_counts", {})
	if counts.is_empty():
		counts = {}
	context["_loop_counts"] = counts
	var lid := get_instance_id()
	var n := int(counts.get(lid, 0))
	# 让条件读到"本循环"的计数（而不是外层循环的）
	context["repeat_count"] = n

	var max_r := int(params.get("max_repeats", 50))
	if n >= max_r:
		_append_log("循环达到上限 %d，终止" % max_r, "SKILL")
		return

	var depth := int(context.get("_cf_depth", 0))
	if depth >= ControlFlowUtil.MAX_CONTROL_FLOW_DEPTH:
		_append_log("循环超过嵌套上限，中断", "SYSTEM")
		return

	# ★ while：每轮（含首轮）先判停止条件
	var stop := str(params.get("stop_condition", ""))
	if not stop.is_empty():
		var ev := ConditionEvaluator.evaluate(stop, context)
		if not bool(ev.get("ok", false)):
			# 条件求值失败 → 立即终止（绝不"失败即继续"跑满 max_repeats）
			_append_log("循环第 %d 轮：停止条件[%s]求值失败(%s) → 终止"
				% [n, stop, str(ev.get("error", ""))], "SYSTEM")
			return
		var met := bool(ev.get("value", false))
		_append_log("循环第 %d 轮：停止条件[%s]=%s → %s"
			% [n, stop, str(met), "停止" if met else "继续"], "SKILL")
		if met:
			return
	else:
		_append_log("循环缺少 stop_condition，将由 max_repeats=%d 终止" % max_r, "SYSTEM")

	var effects := ControlFlowUtil.build_effects(params.get("repeat_effects", []))
	if effects.is_empty():
		_append_log("循环体为空，终止", "SYSTEM")
		return

	# 1) 先压"下一次自身"：本实例计数 +1，_cf_depth 不变（迭代 ≠ 嵌套）
	counts[lid] = n + 1
	var next_ctx := context.duplicate()
	next_ctx["_loop_counts"] = counts
	next_ctx["repeat_count"] = n + 1
	stack.push(self, next_ctx)

	# 2) 再压本轮效果（逆序）→ 本轮先跑，跑完才轮到下一次自身再判定
	var child_ctx := context.duplicate()
	child_ctx["_loop_counts"] = counts
	child_ctx["_cf_depth"] = depth + 1
	child_ctx["repeat_count"] = n
	ControlFlowUtil.push_reversed(stack, effects, child_ctx)

	_append_log("循环第 %d 轮：压入 %d 个效果" % [n, effects.size()], "SKILL")
