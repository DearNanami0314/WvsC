class_name TarotPathView
extends Control

# =========================================================
# 已选路径时间轴 (Demo 1.4 / 表现层修订)
# 职责：视图主区域，从左到右放大展示已选中的塔罗牌（含卡面美术）
#   - 横向可滚动，自动滚到最新一张
#   - 纯显示，不含游戏逻辑
# =========================================================

const ITEM_SIZE := Vector2(150, 300)   # 1:2 竖长牌，比候选牌大
const ITEM_GAP := 20.0
const DETAIL_HOVER := preload("res://Core/Details/detail_hover.gd")
const TAROT_DETAIL := preload("res://Core/Details/builders/tarot_detail_builder.gd")

var _content: Control = null
var _items: Array[Control] = []
var _content_width := 0.0


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_ensure_content()


func _ensure_content() -> void:
	if _content != null:
		return
	_content = Control.new()
	_content.name = "Content"
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_content)


## 设置路径内容（cards: Array[TarotCard]）
func set_path(cards: Array) -> void:
	if _content == null:
		_ensure_content()
	for it in _items:
		if is_instance_valid(it):
			it.queue_free()
	_items.clear()
	var x := 0.0
	for card in cards:
		var item := _make_item(card)
		item.position = Vector2(x, (size.y - ITEM_SIZE.y) * 0.5)
		_content.add_child(item)
		_items.append(item)
		x += ITEM_SIZE.x + ITEM_GAP
	_content_width = x
	_scroll_to_end()


func clear() -> void:
	set_path([])


# =========================================================
# 滚动
# =========================================================

func _scroll_to_end() -> void:
	if _content == null:
		return
	var max_scroll: float = maxf(0.0, _content_width - size.x)
	_content.position.x = -max_scroll


func _gui_input(event: InputEvent) -> void:
	if _content == null or event is not InputEventMouseButton:
		return
	var mb := event as InputEventMouseButton
	if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
		_content.position.x = minf(0.0, _content.position.x + (ITEM_SIZE.x + ITEM_GAP))
	elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		var max_scroll: float = maxf(0.0, _content_width - size.x)
		_content.position.x = maxf(-max_scroll, _content.position.x - (ITEM_SIZE.x + ITEM_GAP))


# =========================================================
# 内部
# =========================================================

func _make_item(card) -> Control:
	var item := Control.new()
	item.custom_minimum_size = ITEM_SIZE
	item.size = ITEM_SIZE
	item.mouse_filter = Control.MOUSE_FILTER_PASS
	DETAIL_HOVER.attach(item, func(): return TAROT_DETAIL.build(card))

	var art := TextureRect.new()
	art.name = "Art"
	art.texture = card.art_texture if card != null else null
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.add_child(art)

	var name_lbl := Label.new()
	name_lbl.name = "Name"
	name_lbl.text = str(card.display_name) if card != null else ""
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	name_lbl.offset_top = -34
	name_lbl.offset_bottom = -4
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_lbl.add_theme_font_size_override("font_size", 16)
	name_lbl.add_theme_color_override("font_color", Color.WHITE)
	name_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 1))
	name_lbl.add_theme_constant_override("shadow_offset_x", 1)
	name_lbl.add_theme_constant_override("shadow_offset_y", 1)
	item.add_child(name_lbl)

	return item
