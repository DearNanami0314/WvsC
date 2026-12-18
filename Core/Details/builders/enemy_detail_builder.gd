extends RefCounted

# =========================================================
# 怪物详情 Builder (Demo 1.9-P2)
# 职责：EnemyData + EnemyController + 运行时组件 → DetailPayload
# 覆盖：HP/护甲/威势/分类、词条、时间轴、状态、二阶段
# =========================================================

const PAYLOAD := preload("res://Core/Details/detail_payload.gd")
const ICONS := preload("res://Core/Details/detail_icon_registry.gd")
const TRAITS := preload("res://Core/Details/builders/trait_detail_builder.gd")


static func build(enemy_node) -> RefCounted:
	var p = PAYLOAD.new()
	if enemy_node == null:
		p.title = "空敌人"
		return p

	var ctrl = enemy_node.get_node_or_null("EnemyController")
	var data = ctrl.get("_data") if ctrl != null else null
	if data == null:
		var trait_comp = enemy_node.get_node_or_null("EnemyTraitComponent")
		if trait_comp != null and trait_comp.has_method("get_enemy_data"):
			data = trait_comp.get_enemy_data()
	if data == null:
		p.title = str(enemy_node.name)
		p.description = "找不到怪物数据。"
		return p

	p.title = str(data.enemy_name)
	p.subtitle = "怪物 · %s" % str(data.type)
	p.type_label = "怪物"
	var sprite = enemy_node.get_node_or_null("EnemyUI/Sprite")
	if sprite != null and sprite.texture != null:
		p.icon = sprite.texture
	else:
		p.icon = ICONS.monster_icon()

	var life = enemy_node.get_node_or_null("LifeComponent")
	if life != null:
		p.add_stat("生命", "%d / %d" % [int(life.current_hp), int(life.max_hp)])
	var block = enemy_node.get_node_or_null("BlockComponent")
	if block != null:
		p.add_stat("护甲", str(int(block.get("current_block"))))
	p.add_stat("威势", str(int(data.might)))
	var danger := int(data.get("danger"))
	p.add_stat("危险度", str(danger) if danger >= 1 and danger <= 6 else "？？？")
	p.add_stat("分类", str(data.type))

	var trait_lines := TRAITS.trait_lines(data)
	p.add_section("词条", trait_lines)

	if ctrl != null and bool(ctrl.get("time_bar_active")):
		var pos := int(ctrl.get("time_bar_position"))
		var start := int(ctrl.get("time_bar_start"))
		var skill_name := ""
		if ctrl.has_method("get_time_axis_skill_name"):
			skill_name = str(ctrl.call("get_time_axis_skill_name"))
		if skill_name.is_empty():
			skill_name = str(ctrl.get("time_bar_skill_id"))
		p.add_section("时间轴", [
			"位置：%d / %d" % [pos, start],
			"下一次：%s" % (skill_name if not skill_name.is_empty() else "?"),
		])

	var status_comp = enemy_node.get_node_or_null("StatusComponent")
	if status_comp != null and status_comp.has_method("get_statuses"):
		var lines: Array[String] = []
		for st in status_comp.get_statuses():
			if st == null or st.data == null:
				continue
			lines.append("%s ×%d" % [str(st.data.status_name), int(st.current_stacks)])
		p.add_section("状态", lines)

	if bool(data.has_phase_two):
		var ratio := float(data.phase_two_hp_ratio)
		p.add_section("二阶段", [
			"生命低于 %d%% 时触发。" % int(ratio * 100.0),
			"当前阶段：%s" % (
				"二阶段" if ctrl != null and bool(ctrl.get("_phase_two_activated")) else "一阶段"
			),
		])

	var desc := str(data.description).strip_edges()
	p.description = desc if not desc.is_empty() else "该怪物暂无详细描述。"
	p.footer = "ID: %s" % str(data.id)
	if ctrl != null:
		p.footer += " · 序号: %d" % int(ctrl.get("_enemy_index"))
	return p
