class_name ChoiceOverlay
extends CanvasLayer

# =========================================================
# 通用选择弹窗 (Demo 0.7)
# 职责：渲染 ChoiceService 的 request，玩家点击后回传 result
#       支持 单选/多选/禁用选项/可取消
# 暴露 present(request) -> result（协程，UIChoiceProvider 调用）
# =========================================================

signal _selection_done(result: Dictionary)

@onready var _root: Control = $Root
@onready var _title: Label = $Root/Panel/VBox/Title
@onready var _prompt: Label = $Root/Panel/VBox/Prompt
@onready var _option_box: VBoxContainer = $Root/Panel/VBox/OptionScroll/OptionContent
@onready var _confirm_bar: HBoxContainer = $Root/Panel/VBox/ConfirmBar
@onready var _confirm_btn: Button = $Root/Panel/VBox/ConfirmBar/ConfirmButton
@onready var _cancel_btn: Button = $Root/Panel/VBox/ConfirmBar/CancelButton

const CARD_UI_SCENE := preload("res://Scenes/CardUI/card_ui.tscn")

var _mode: String = "single"
var _min: int = 1
var _max: int = 1
var _options: Array = []
var _selected_ids: Array = []
## id -> Button / CardUI
var _option_nodes: Dictionary = {}
## 禁用卡牌选项
var _disabled_ids: Dictionary = {}


func _ready() -> void:
	_root.visible = false
	_confirm_btn.pressed.connect(_on_confirm)
	_cancel_btn.pressed.connect(_on_cancel)


## 协程：展示并等待玩家完成选择
func present(request: Dictionary) -> Dictionary:
	_mode = str(request.get("mode", "single"))
	_min = int(request.get("min", 1))
	_max = int(request.get("max", 1))
	_options = request.get("options", [])
	_selected_ids = []

	_title.text = str(request.get("title", ""))
	_prompt.text = str(request.get("prompt", ""))
	_cancel_btn.visible = bool(request.get("cancelable", false))

	_rebuild_options()
	# 单选模式点按钮即完成，无需确认条；多选需要确认
	_confirm_bar.visible = (_mode == "multi") or _cancel_btn.visible
	_update_confirm_enabled()

	_root.visible = true
	var result: Dictionary = await _selection_done
	_root.visible = false
	return result


func _rebuild_options() -> void:
	for child in _option_box.get_children():
		child.queue_free()
	_option_nodes.clear()
	_disabled_ids.clear()

	var grid: GridContainer = null
	for opt in _options:
		var oid := str(opt.get("id", ""))
		var payload = opt.get("payload")
		var enabled := bool(opt.get("enabled", true))

		if payload is CardData:
			if grid == null:
				grid = GridContainer.new()
				grid.columns = 5
				grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				grid.mouse_filter = Control.MOUSE_FILTER_PASS
				grid.add_theme_constant_override("h_separation", 8)
				grid.add_theme_constant_override("v_separation", 8)
				_option_box.add_child(grid)
			var card_ui := CARD_UI_SCENE.instantiate() as CardUI
			card_ui.card_data = payload
			# PASS 让滚轮继续传给 ScrollContainer；左键仍由 CardUI 处理
			card_ui.mouse_filter = Control.MOUSE_FILTER_PASS
			card_ui.clicked.connect(_on_card_option_clicked.bind(oid))
			if not enabled:
				card_ui.modulate = Color(0.5, 0.5, 0.5, 1.0)
				_disabled_ids[oid] = true
			grid.add_child(card_ui)
			_option_nodes[oid] = card_ui
		else:
			var btn := Button.new()
			btn.custom_minimum_size = Vector2(0, 44)
			btn.text = str(opt.get("label", oid))
			btn.disabled = not enabled
			btn.toggle_mode = (_mode == "multi")
			btn.pressed.connect(_on_option_pressed.bind(oid))
			_option_box.add_child(btn)
			_option_nodes[oid] = btn
			if not enabled:
				_disabled_ids[oid] = true


func _on_card_option_clicked(_card: CardData, oid: String) -> void:
	_on_option_pressed(oid)


func _on_option_pressed(oid: String) -> void:
	if _disabled_ids.has(oid):
		_apply_visual(oid, false)
		return
	if _mode == "single":
		# 单选：立即完成
		_finish([oid])
		return
	# 多选：切换选中态
	if oid in _selected_ids:
		_selected_ids.erase(oid)
		_apply_visual(oid, false)
	else:
		if _selected_ids.size() >= _max:
			# 超过上限：忽略并回弹
			_apply_visual(oid, false)
			return
		_selected_ids.append(oid)
		_apply_visual(oid, true)
	_update_confirm_enabled()


func _apply_visual(oid: String, selected: bool) -> void:
	var node = _option_nodes.get(oid)
	if node is Button:
		(node as Button).button_pressed = selected
	elif node is CardUI:
		(node as CardUI).selected = selected


func _update_confirm_enabled() -> void:
	if _mode == "multi":
		_confirm_btn.disabled = _selected_ids.size() < _min or _selected_ids.size() > _max
		_confirm_btn.text = "确认 (%d/%d)" % [_selected_ids.size(), _max]
	else:
		_confirm_btn.disabled = false


func _on_confirm() -> void:
	_finish(_selected_ids.duplicate())


func _on_cancel() -> void:
	_selection_done.emit({"cancelled": true, "ids": [], "payloads": []})


func _finish(ids: Array) -> void:
	var payloads: Array = []
	for oid in ids:
		for opt in _options:
			if str(opt.get("id", "")) == oid:
				payloads.append(opt.get("payload"))
				break
	_selection_done.emit({"cancelled": false, "ids": ids, "payloads": payloads})