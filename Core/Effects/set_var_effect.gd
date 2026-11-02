class_name SetVarEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 把表达式结果写入共享变量袋 context["vars"]，供后续效果的 amount_expr / 条件使用
# params:
#   name: String   变量名
#   expr: String   表达式（可用 info / q / vars）
# 说明：vars 是"同一技能链共享的 Dictionary"（浅拷贝保留引用），
#       由 EffectStack.push 保证存在。
# =========================================================


func execute(context: Dictionary) -> void:
	var var_name := str(params.get("name", "")).strip_edges()
	if var_name.is_empty():
		_append_log("set_var 跳过：name 为空", "SYSTEM")
		return

	var expr := str(params.get("expr", "")).strip_edges()
	if expr.is_empty():
		_append_log("set_var[%s] 跳过：expr 为空" % var_name, "SYSTEM")
		return

	var r := ConditionEvaluator.evaluate_value(expr, context)
	if not bool(r.get("ok", false)):
		_append_log("set_var[%s] 求值失败: %s" % [var_name, str(r.get("error", ""))], "SYSTEM")
		return

	var vars: Dictionary = context.get("vars", {})
	context["vars"] = vars
	vars[var_name] = r.get("value")
