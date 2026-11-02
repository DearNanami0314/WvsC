class_name SequenceEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 顺序效果 (Demo 1.6)
# 职责：把一组子效果按配置顺序依次执行（只压栈，不直接 execute）
# params:
#   "effects": Array[ConfiguredEffect]
# 注意：项目已有 EffectSequence(Resource)，本类是其 BaseEffect 版本，勿混淆
# =========================================================


func execute(context: Dictionary) -> void:
	var stack := ControlFlowUtil.get_stack(context)
	if stack == null:
		_append_log("顺序效果跳过：无 effect_stack", "SYSTEM")
		return

	var depth := int(context.get("_cf_depth", 0))
	if depth >= ControlFlowUtil.MAX_CONTROL_FLOW_DEPTH:
		_append_log("顺序效果超过嵌套上限 %d，中断" % ControlFlowUtil.MAX_CONTROL_FLOW_DEPTH, "SYSTEM")
		return

	var effects := ControlFlowUtil.build_effects(params.get("effects", []))
	if effects.is_empty():
		return

	var child_ctx := context.duplicate()
	child_ctx["_cf_depth"] = depth + 1
	ControlFlowUtil.push_reversed(stack, effects, child_ctx)
	_append_log("顺序效果：压入 %d 个效果（depth=%d）" % [effects.size(), depth + 1], "SKILL")
