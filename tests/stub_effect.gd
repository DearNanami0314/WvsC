class_name ControlFlowTestStub
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 控制流效果测试专用桩 (Demo 1.6)
# 职责：不碰世界状态，仅把 params.label 追加到 context["log"]（共享数组）
# 说明：刻意避免 static var（Godot 4.7 下 static var 在退出期会偶发崩溃）
# =========================================================


func execute(context: Dictionary) -> void:
	var log = context.get("log")
	if log is Array:
		log.append(str(params.get("label", "?")))
