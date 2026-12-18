class_name TarotCandidateView
extends Control

# =========================================================
# 三选一候选牌区 (Demo 1.4 / 表现层修订)
# 职责：在右侧展示最多 3 张较小的候选牌（含卡面美术）
#   - 高亮重要剧情牌；锁定其余
#   - 纯 UI；点击通过 candidate_clicked 信号上抛
# Demo 1.6: 改存"唯一句柄"（handle = "card_id#seq"），
#   使重复同名卡也能被精确选中（修复三选一因重名退化为二选一）
# =========================================================

signal candidate_clicked(handle: String)

const MAX_SLOTS := 3
const CARD_SIZE := Vector2(132, 264)   # 1:2 竖长牌，比路径牌小
const CARD_GAP := 24.0
const DETAIL_HOVER := preload("res://Core/Details/detail_hover.gd")
const TAROT_DETAIL := preload("res://Core/Details/builders/tarot_detail_builder.gd")

var _buttons: Array[Button] = []
var _arts: Array[TextureRect] = []
var _name_labels: Array[Label] = []
var _handles: Array[String] = []
var _cards: Array = []


func _ready() -> void:
	_build_slots()


func _build_slots() -> void:
	for i in range(MAX_SLOTS):
		var btn := Button.new()
		btn.custom_minimum_size = CARD_SIZE
		btn.size = CARD_SIZE
		btn.position = Vector2(i * (CARD_SIZE.x + CARD_GAP), 0)
		btn.visible = false
		btn.focus_mode = Control.FOCUS_NONE

		# 卡面美术
		var art := TextureRect.new()
		art.name = "Art"
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.set_anchors_preset(Control.PRESET_FULL_RECT)
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(art)

		# 卡名（底部覆盖）
		var name_lbl := Label.new()
		name_lbl.name = "Name"
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		name_lbl.offset_top = -32
		name_lbl.offset_bottom = -4
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_lbl.add_theme_font_size_override("font_size", 16)
		name_lbl.add_theme_color_override("font_color", Color.WHITE)
		name_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 1))
		name_lbl.add_theme_constant_override("shadow_offset_x", 1)
		name_lbl.add_theme_constant_override("shadow_offset_y", 1)
		btn.add_child(name_lbl)

		btn.pressed.connect(_on_slot_pressed.bind(i))
		add_child(btn)
		var idx := i
		DETAIL_HOVER.attach(btn, func():
			if idx >= 0 and idx < _cards.size():
				return TAROT_DETAIL.build(_cards[idx])
			return null
		)

		_buttons.append(btn)
		_arts.append(art)
		_name_labels.append(name_lbl)
		_cards.append(null)


## 设置候选牌
## cards: Array[TarotCard]（可为 null 占位）
## handles: Array[String] 与 cards 一一对应的唯一句柄
## priority_handle: 强制优先选择的句柄（无则空）
func set_cards(cards: Array, handles: Array = [], priority_handle: String = "") -> void:
	_handles.clear()
	for i in range(MAX_SLOTS):
		var btn := _buttons[i]
		if i < cards.size():
			var card = cards[i]
			var h: String = str(handles[i]) if i < handles.size() else ""
			_handles.append(h)
			if i < _cards.size():
				_cards[i] = card
			_arts[i].texture = card.art_texture if card != null else null
			_name_labels[i].text = str(card.display_name) if card != null else "未知卡牌"
			btn.visible = true
			btn.modulate = Color(1, 1, 1, 1)
			btn.disabled = false
		else:
			btn.visible = false
			btn.disabled = false
			_arts[i].texture = null
			_name_labels[i].text = ""
			if i < _cards.size():
				_cards[i] = null
	# 剧情优先锁定
	if not priority_handle.is_empty():
		for i in range(_handles.size()):
			if _handles[i] == priority_handle:
				_buttons[i].modulate = Color(1.25, 1.15, 0.75, 1.0)   # 高亮
			else:
				_buttons[i].disabled = true
				_buttons[i].modulate = Color(0.5, 0.5, 0.55, 0.7)      # 锁定变暗


## 清空显示
func clear_cards() -> void:
	for i in range(MAX_SLOTS):
		_buttons[i].visible = false
		_buttons[i].disabled = false
		_arts[i].texture = null
		_name_labels[i].text = ""
		if i < _cards.size():
			_cards[i] = null
	_handles.clear()


## 某槽位中心（全局坐标），供抽牌飞入动画用
func get_slot_global_center(index: int) -> Vector2:
	if index < 0 or index >= MAX_SLOTS:
		return Vector2.ZERO
	return _buttons[index].global_position + _buttons[index].size * 0.5


func _on_slot_pressed(index: int) -> void:
	if index < 0 or index >= _handles.size():
		return
	var h := _handles[index]
	if h.is_empty():
		return
	candidate_clicked.emit(h)
