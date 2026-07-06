class_name ApplyStatusEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 施加状态效果 (Demo 0.7)
# 职责：读取 StatusData 配置，在目标身上施加状态
# params 约定：
#   - status_data: StatusData   # 拖入 .tres
#   - stacks: int              # 层数，默认 1
# =========================================================


func execute(context: Dictionary) -> void:
	var status_data: StatusData = params.get("status_data") as StatusData
	var stacks: int = int(params.get("stacks", 1))

	if status_data == null:
		_append_log("施加状态跳过：status_data 为空")
		return

	var targets: Array = context.get("targets", [])
	if targets.is_empty():
		_append_log("施加状态跳过：无目标")
		return

	var applied := 0
	for target in targets:
		if target == null:
			continue

		# 查找目标上的 StatusComponent
		var comp: StatusComponent = null
		if target is Node:
			if target.has_node("StatusComponent"):
				comp = target.get_node("StatusComponent") as StatusComponent
			else:
				# 组件不在target上 → 查父节点（如 EnemyUI → Enemy_0）
				var parent = target.get_parent()
				if parent and parent.has_node("StatusComponent"):
					comp = parent.get_node("StatusComponent") as StatusComponent

		if comp == null:
			_append_log("施加状态跳过：目标无 StatusComponent")
			continue

		comp.apply_status(status_data, stacks)
		applied += 1

	_append_log("施加状态效果：%s x%d → %d 目标" % [status_data.status_name, stacks, applied])