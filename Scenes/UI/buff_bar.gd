class_name BuffBar
extends HBoxContainer

# =========================================================
# 持续 BUFF 图标栏 (Demo 1.9-P2)
# 职责：显示当前持续 N 场的 BUFF 图标与剩余场数
# 悬停图标 → BUFF 详情
# =========================================================

const DETAIL_HOVER := preload("res://Core/Details/detail_hover.gd")
const BUFF_DETAIL := preload("res://Core/Details/builders/buff_detail_builder.gd")
const BUFF_REGISTRY := preload("res://Generated/battle_buff_registry.gd")
const ICONS := preload("res://Core/Details/detail_icon_registry.gd")

var _signature := ""


func _ready() -> void:
	add_theme_constant_override("separation", 4)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	refresh()


func refresh(stats = null) -> void:
	var cs = stats if stats != null else RunManager.character_stats
	var entries: Array = cs.active_buffs if cs != null else []
	var sig_parts: Array[String] = []
	for entry in entries:
		sig_parts.append("%s:%d" % [str(entry.get("id", "")), int(entry.get("remaining_battles", 0))])
	var sig := "|".join(sig_parts)
	if sig == _signature:
		return
	_signature = sig
	_clear()

	for entry in entries:
		var data = BUFF_REGISTRY.get_entry(str(entry.get("id", "")))
		if data == null:
			continue
		var cell := HBoxContainer.new()
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_theme_constant_override("separation", 1)
		add_child(cell)

		var icon := TextureRect.new()
		icon.texture = ICONS.buff_icon(data)
		icon.custom_minimum_size = Vector2(28, 28)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_PASS
		cell.add_child(icon)

		var label := Label.new()
		label.text = str(int(entry.get("remaining_battles", 0)))
		label.add_theme_font_size_override("font_size", 10)
		label.add_theme_color_override("font_color", Color.WHITE)
		label.add_theme_color_override("font_outline_color", Color.BLACK)
		label.add_theme_constant_override("outline_size", 2)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(label)

		var entry_ref = entry
		DETAIL_HOVER.attach(icon, func(): return BUFF_DETAIL.build_active(entry_ref))


func _clear() -> void:
	for child in get_children():
		child.free()
