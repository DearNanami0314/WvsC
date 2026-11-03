class_name CardUI
extends Control

signal clicked(card_data: CardData)

# =========================================================
# 卡牌可视化控件（对标教程 card_ui.gd 的数据注入写法）
# 当前先实现展示，不做拖拽状态机
# =========================================================

@export var card_data: CardData : set = _set_card_data

@onready var title: Label = $Panel/VBox/Title
@onready var name_label: Label = $Panel/VBox/Name
@onready var panel: Panel = $Panel

var selected := false : set = set_selected
var corrupted := false : set = set_corrupted


func _set_card_data(value: CardData) -> void:
	if not is_node_ready():
		Log.d("[DBG-CardUI] _set_card_data: 节点未 ready, await ready (value=%s)" % [value.get("id") if value else "null"])
		await ready

	card_data = value
	if not card_data:
		Log.d("[DBG-CardUI] _set_card_data: card_data 为 null, 清空显示")
		title.text = ""
		name_label.text = ""
		name_label.visible = false
		return

	var short_text: String = card_data.get_short_text()
	title.text = short_text

	# 同花色/点数可能有多个版本（如旧 ♠K 与新的「毒牙」），用小字显示名字区分
	var display: String = card_data.display_name
	if display.is_empty() or display == short_text:
		name_label.text = ""
		name_label.visible = false
	else:
		name_label.text = display
		name_label.visible = true

	# 被变过的牌加“变”标记
	if card_data is CardInstance and card_data.is_transformed():
		name_label.visible = true
		if display.is_empty() or display == short_text:
			name_label.text = "变"
		else:
			name_label.text = "变 " + display


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		Log.d("[DBG-CardUI] _gui_input: 鼠标左键, card_data=%s" % [card_data.id if card_data else "NULL"])
		clicked.emit(card_data)
		accept_event()


func set_selected(value: bool) -> void:
	# 只在值真正变化时才打日志，避免刷屏
	var changed := (selected != value)
	selected = value
	if not is_node_ready():
		if changed:
			Log.d("[DBG-CardUI] set_selected: 节点未 ready, 高亮待定 (value=%s)" % str(value))
		return

	if not changed:
		return  # 值没变，不打日志不做操作

	# 选中时轻微高亮
	if selected:
		panel.self_modulate = Color(1.0, 0.85, 0.45, 1.0)
		title.add_theme_color_override("font_color", Color.BLACK)
	else:
		panel.self_modulate = Color(1, 1, 1, 1)
		title.remove_theme_color_override("font_color")

	# 腐蚀覆盖层优先
	if corrupted:
		panel.self_modulate = Color(0.5, 0.2, 0.6, 1.0)
		title.add_theme_color_override("font_color", Color(0.8, 0.4, 1.0))


func set_corrupted(value: bool) -> void:
	corrupted = value
	if not is_node_ready():
		return
	if corrupted:
		panel.self_modulate = Color(0.5, 0.2, 0.6, 1.0)
		title.add_theme_color_override("font_color", Color(0.8, 0.4, 1.0))
	else:
		# 恢复正常（由 set_selected 覆盖）
		set_selected(selected)
