class_name SystemHUD
extends CanvasLayer

# =========================================================
# 系统 HUD 层（最高层）
# 职责：右上角按钮（存档/日志/帮助/情况/设置）+ 快捷键
# F1=存档 F2=日志 F3=帮助 F5=情况
# =========================================================

@onready var save_button: Button = %SaveButton
@onready var log_button: Button = %LogButton
@onready var help_button: Button = %HelpButton
@onready var situation_button: Button = %SituationButton
@onready var settings_button: Button = %SettingsButton
@onready var save_panel: Control = %SavePanel
@onready var save_now_button: Button = %SaveNowButton
@onready var load_now_button: Button = %LoadNowButton
@onready var close_button: Button = %CloseButton

var _save_panel_open: bool = false


func _ready() -> void:
	layer = 10
	save_button.pressed.connect(_on_save_button)
	log_button.pressed.connect(_on_log_button)
	help_button.pressed.connect(_on_help_button)
	situation_button.pressed.connect(_on_situation_button)
	settings_button.pressed.connect(_on_settings_button)
	save_now_button.pressed.connect(_on_save_now)
	load_now_button.pressed.connect(_on_load_now)
	close_button.pressed.connect(_toggle_save_panel)
	save_panel.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed:
		return
	match event.keycode:
		KEY_F1:
			_toggle_save_panel()
			get_viewport().set_input_as_handled()
		KEY_F2:
			_on_log_button()
			get_viewport().set_input_as_handled()
		KEY_F3:
			_on_help_button()
			get_viewport().set_input_as_handled()
		KEY_F5:
			_on_situation_button()
			get_viewport().set_input_as_handled()


## 存档面板显隐
func _toggle_save_panel() -> void:
	_save_panel_open = not _save_panel_open
	save_panel.visible = _save_panel_open
	if _save_panel_open:
		_refresh_save_panel()


func _on_save_button() -> void:
	_toggle_save_panel()


func _on_log_button() -> void:
	if Log._panel != null:
		Log._panel.toggle_from_shortcut()


func _on_help_button() -> void:
	# HelpPanel 是全局节点（由 LogManager 实例化），通过 Log._help_panel 访问
	if Log._help_panel != null:
		Log._help_panel.toggle()


func _on_situation_button() -> void:
	# SituationPanel 是全局节点（由 LogManager 实例化），通过 Log._situation_panel 访问
	if Log._situation_panel != null:
		Log._situation_panel.toggle()


func _on_settings_button() -> void:
	Log.d("[SystemHUD] 设置功能暂未实现")


# =========================================================
# 存档面板（仅 存档/读取/关闭）
# =========================================================

func _refresh_save_panel() -> void:
	var info_label: Label = save_panel.get_node_or_null("VBox/InfoLabel")
	if info_label == null:
		return
	if SaveManager.has_save():
		var save_data := SaveManager.load_game()
		var ts: String = save_data.get("timestamp", "?")
		var node_id: String = save_data.get("run_state", {}).get("current_node_id", "?")
		var stage: int = int(save_data.get("character_stats", {}).get("stage_index", 0))
		info_label.text = "存档存在\n时间: %s\n节点: %s\n关卡: %d" % [ts, node_id, stage]
		load_now_button.disabled = false
	else:
		info_label.text = "无存档"
		load_now_button.disabled = true


func _on_save_now() -> void:
	SaveManager.save_game()
	_refresh_save_panel()


func _on_load_now() -> void:
	_save_panel_open = false
	save_panel.visible = false
	# 重新加载场景，RunManager._ready 会自动从存档恢复
	get_tree().reload_current_scene()
