extends RefCounted

# =========================================================
# 时间轴 Token 详情 Builder (Demo 1.9-P2)
# 职责：带「混沌因子」的敌人 token → DetailPayload
# =========================================================

const PAYLOAD := preload("res://Core/Details/detail_payload.gd")
const ICONS := preload("res://Core/Details/detail_icon_registry.gd")
const TRAIT_REGISTRY := preload("res://Generated/enemy_trait_registry.gd")


static func build(ctrl) -> RefCounted:
	var p = PAYLOAD.new()
	p.title = "混沌因子"
	p.type_label = "时间轴"
	p.icon = ICONS.monster_icon()

	if ctrl == null:
		p.subtitle = "未知敌人"
		p.description = "找不到时间轴 token 对应的敌人。"
		return p

	var data = ctrl.get("_data")
	var enemy_name := str(data.enemy_name) if data != null else "?"
	p.subtitle = enemy_name

	var pos := int(ctrl.get("time_bar_position"))
	var start := int(ctrl.get("time_bar_start"))
	p.add_stat("当前位置", "%d / %d" % [pos, start])
	p.add_stat("起点", str(start))

	var skill_name := ""
	if ctrl.has_method("get_time_axis_skill_name"):
		skill_name = str(ctrl.call("get_time_axis_skill_name"))
	if skill_name.is_empty():
		skill_name = str(ctrl.get("time_bar_skill_id"))
	p.add_stat("下一次触发", skill_name if not skill_name.is_empty() else "?")

	var trait_data = TRAIT_REGISTRY.get_entry("chaos_factor")
	var desc := str(trait_data.description) if trait_data != null else ""
	p.description = desc if not desc.is_empty() else "敌方非单张行动推动时间轴，抵达 0 时触发时间轴技能。"
	p.add_section("规则", [
		"一轮结束：所有 token -1。",
		"敌方非单张技能造成实际伤害：所有 token -1（每个技能一次）。",
		"到 0：执行时间轴技能并回到起点。",
	])
	p.footer = "enemy_index: %d" % int(ctrl.get("_enemy_index"))
	return p
