extends RefCounted

# =========================================================
# 随从详情 Builder (Demo 1.9-P2)
# 职责：当前出战 CompanionData → DetailPayload
# =========================================================

const PAYLOAD := preload("res://Core/Details/detail_payload.gd")
const ICONS := preload("res://Core/Details/detail_icon_registry.gd")
const COMPANION_SERVICE := preload("res://Core/Companions/companion_service.gd")


static func build_active(stats) -> RefCounted:
	return build_data(COMPANION_SERVICE.get_active(stats))


static func build_data(data) -> RefCounted:
	var p = PAYLOAD.new()
	if data == null:
		p.title = "无随从"
		p.description = "当前没有出战随从。"
		return p

	p.title = str(data.companion_name)
	p.subtitle = "随从 · 玩家回合结束行动"
	p.type_label = "随从"
	p.icon = ICONS.companion_icon(data)
	p.add_stat("目标", _target_text(str(data.target)))
	p.add_stat("效果数", str(data.effects.size()))

	var effect_lines: Array[String] = []
	for cfg in data.effects:
		if cfg == null:
			continue
		var path := str(cfg.effect_script_path)
		if not path.is_empty():
			effect_lines.append(path.get_file())
	p.add_section("效果序列", effect_lines)
	p.add_section("规则", [
		"玩家回合结束、敌方行动前结算。",
		"没有生命/牌/技能，不显示血条。",
	])

	var desc := str(data.description).strip_edges()
	p.description = desc if not desc.is_empty() else "该随从暂无详细描述。"
	p.footer = "ID: %s" % str(data.id)
	return p


static func _target_text(target: String) -> String:
	match target:
		"single_enemy":
			return "首个存活敌人"
		"all_enemies":
			return "所有存活敌人"
		_:
			return "玩家"
