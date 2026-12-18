class_name MaintainedLinkEffect
extends BaseEffect

# =========================================================
# 施加一对关联的「维持」状态
# params（extra_params）：
#   target_status_id : 施加给技能目标的状态 id
#   self_status_id   : 施加给施法者自身的状态 id
#   stacks           : 层数（默认 1）
# 两个状态共享 source_id；任一方移除时另一方一并移除。
# =========================================================

const STATUS_REGISTRY := preload("res://Generated/status_registry.gd")


func execute(context: Dictionary) -> void:
	var target_status_id := str(params.get("target_status_id", ""))
	var self_status_id := str(params.get("self_status_id", ""))
	var a: StatusData = STATUS_REGISTRY.get_entry(target_status_id) as StatusData
	var b: StatusData = STATUS_REGISTRY.get_entry(self_status_id) as StatusData
	if a == null or b == null:
		_append_log("关联状态施加失败：未找到状态 %s / %s" % [target_status_id, self_status_id])
		return
	var caster = context.get("source_node")
	if not (caster is Node):
		_append_log("关联状态施加失败：缺少施法者节点")
		return
	var caster_comp = _status_comp_of(caster as Node)
	if caster_comp == null:
		_append_log("关联状态施加失败：施法者缺少 StatusComponent")
		return
	var targets := _resolve_targets(context)
	var target_comp = null
	for t in targets:
		if t is Node:
			target_comp = _status_comp_of(t as Node)
			if target_comp != null:
				break
	if target_comp == null:
		_append_log("关联状态施加失败：目标缺少 StatusComponent")
		return

	var stacks_count := maxi(_param_int(context, "stacks", 1), 1)
	var source_id := "maintain:%s" % (caster as Node).name
	var caster_side := int(context.get("caster_side", Phase.Side.ENEMY))
	target_comp.apply_status(a, stacks_count, caster, caster_side, 0, source_id, false, false, -1, "")
	caster_comp.apply_status(b, stacks_count, caster, caster_side, 0, source_id, false, false, -1, "")

	var st_target = target_comp.get_status_instance(a.id, source_id)
	var st_self = caster_comp.get_status_instance(b.id, source_id)
	if st_target != null and st_self != null:
		st_target.link_peer = st_self
		st_self.link_peer = st_target
		st_target.maintainer_node = caster
		st_self.maintainer_node = caster
	_append_log("关联维持状态：%s ↔ %s" % [a.status_name, b.status_name])


func _status_comp_of(node: Node) -> Node:
	if node == null:
		return null
	var comp = node.get_node_or_null("StatusComponent")
	if comp != null:
		return comp
	if node.get_parent() != null:
		return node.get_parent().get_node_or_null("StatusComponent")
	return null
