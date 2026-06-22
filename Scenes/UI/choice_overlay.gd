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
@onready var _option_box: VBoxContainer = $Root/Panel/VBox/OptionBox
@onready var _confirm_bar: HBoxContainer = $Root/Panel/VBox/ConfirmBar
@onready var _confirm_btn: Button = $Root/Panel/VBox/ConfirmBar/ConfirmButton
@onready var _cancel_btn: Button = $Root/Panel/VBox/ConfirmBar/CancelButton

var _mode: String = "single"
var _min: int = 1
var _max: int = 1
var _options: Array = []
var _selected_ids: Array = []
var _buttons: Dictionary = {}  # id -> Button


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
	_buttons.clear()

	for opt in _options:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 44)
		btn.text = str(opt.get("label", opt.get("id", "?")))
		btn.disabled = not bool(opt.get("enabled", true))
		btn.toggle_mode = (_mode == "multi")
		var oid: String = str(opt.get("id", ""))
		btn.pressed.connect(_on_option_pressed.bind(oid))
		_option_box.add_child(btn)
		_buttons[oid] = btn


func _on_option_pressed(oid: String) -> void:
	if _mode == "single":
		# 单选：立即完成
		_finish([oid])
		return
	# 多选：切换选中态
	if oid in _selected_ids:
		_selected_ids.erase(oid)
	else:
		if _selected_ids.size() >= _max:
			# 超过上限，取消最早的（或忽略）；这里忽略并回弹
			var btn: Button = _buttons.get(oid)
			if btn: btn.button_pressed = false
			return
		_selected_ids.append(oid)
	_update_confirm_enabled()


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