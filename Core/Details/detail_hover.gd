extends RefCounted

# =========================================================
# 详情悬停触发器 (Demo 1.9-P1)
# 职责：给任意 Control 绑定"悬停 → DetailService.request"与"移出 → cancel"
# 用法：
#   DetailHover.attach(icon_control, func(): return builder.build(obj))
# 说明：不自己建 Timer；所有延迟/固定/关闭由 DetailService 统一管理
# =========================================================

const META_KEY := "_detail_hover_attached"


static func attach(control: Control, builder: Callable) -> void:
	if control == null or not is_instance_valid(control):
		return
	if control.has_meta(META_KEY):
		return
	control.set_meta(META_KEY, true)

	# 纯装饰控件默认 IGNORE，需要改成 PASS 才能收到 mouse_entered
	if control.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		control.mouse_filter = Control.MOUSE_FILTER_PASS

	control.mouse_entered.connect(func() -> void:
		var service = _service()
		if service != null:
			service.call("request", control, builder)
	)
	control.mouse_exited.connect(func() -> void:
		var service = _service()
		if service != null:
			service.call("cancel", control)
	)
	control.tree_exiting.connect(func() -> void:
		var service = _service()
		if service != null:
			service.call("force_close", control)
	)


static func _service():
	var loop := Engine.get_main_loop()
	if loop == null:
		return null
	var root: Node = loop.get("root") as Node
	if root == null:
		return null
	return root.get_node_or_null("DetailService")
