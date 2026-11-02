class_name ControlFlowReentrantStub
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 重入测试桩 (Demo 1.6)
# 用途：execute 中先 push 一个 D，再调用 resolve_all()（嵌套）。
#   - 有重入守卫：嵌套调用直接返回 → D 由最外层处理 → 日志 ["R","after","D"]
#   - 无重入守卫：嵌套调用会立刻抽干 → 日志 ["R","D","after"]
# =========================================================


func execute(context: Dictionary) -> void:
	var log = context.get("log")
	if log is Array:
		log.append(str(params.get("label", "?")))

	if bool(params.get("reenter", false)):
		var stack = context.get("effect_stack")
		if stack != null:
			# 用 get_script().new() 而非 ControlFlowReentrantStub.new()：
			# 避免脚本在自身体内静态引用自己的 class_name（自引用环）
			var d = get_script().new()
			d.setup({"label": "D"})
			stack.push(d, context)
			await stack.resolve_all()   # 嵌套调用：应被守卫直接返回（不重入）
			if log is Array:
				log.append("after")
