class_name ConditionalEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 判断效果 (Demo 1.6)
# 职责：按条件表达式选择 true/false 分支并压栈
# params:
#   "condition": String
#   "if_true_effects": Array[ConfiguredEffect]
#   "if_false_effects": Array[ConfiguredEffect]   （可空）
#   "invert": bool                                （可选，默认 false）
# 边界：condition 为空 → 视为 true；解析/执行失败 → 视为 false（并记日志）
# =========================================================


func execute(context: Dictionary) -> void:
	var stack := ControlFlowUtil.get_stack(context)
	if stack == null:
		_append_log("判断效果跳过：无 effect_stack", "SYSTEM")
		return

	var cond := str(params.get("condition", ""))
	var result := true
	var err_text := ""
	if not cond.is_empty():
		var ev := ConditionEvaluator.evaluate(cond, context)
		if ev.get("ok", false):
			result = bool(ev.get("value", false))
		else:
			result = false
			err_text = str(ev.get("error", ""))

	if bool(params.get("invert", false)):
		result = not result

	var chosen = params.get("if_true_effects", []) if result else params.get("if_false_effects", [])
	var effects := ControlFlowUtil.build_effects(chosen)

	var depth := int(context.get("_cf_depth", 0))
	if depth >= ControlFlowUtil.MAX_CONTROL_FLOW_DEPTH:
		_append_log("判断效果超过嵌套上限，中断", "SYSTEM")
		return

	var child_ctx := context.duplicate()
	child_ctx["_cf_depth"] = depth + 1
	ControlFlowUtil.push_reversed(stack, effects, child_ctx)

	if err_text.is_empty():
		_append_log("判断[%s]=%s → %s 分支，压入 %d 个效果"
			% [cond, str(result), "true" if result else "false", effects.size()], "SKILL")
	else:
		_append_log("判断[%s]解析失败(%s) → 视为 false，压入 %d 个效果"
			% [cond, err_text, effects.size()], "SKILL")
