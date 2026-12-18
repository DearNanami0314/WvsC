class_name SystemHUD
extends CanvasLayer

# =========================================================
# 系统 HUD 层（最高层）
# 职责：右上角按钮（菜单/日志/帮助/情况/设置）+ 快捷键
# F1=菜单 F2=日志 F3=帮助 F5=情况
# Enter：在无按钮/输入框接管时打开/关闭日志（F2 保留为兜底）
#
# 菜单面板三个选项：
#   1. 重新载入 — 读取自动存档（reload_current_scene，RunManager 恢复）
#   2. 回到主菜单 — 切换到 main_menu 场景
#   3. 退出游戏 — 关闭游戏窗口
#
# 自动存档时机：进入探索节点 / 进入战斗节点（由 ExplorationManager/BattleController 调用 SaveManager.save_game()）
# 玩家不可手动存档。
# =========================================================

@onready var save_button: Button = %SaveButton
@onready var log_button: Button = %LogButton
@onready var help_button: Button = %HelpButton
@onready var situation_button: Button = %SituationButton
@onready var settings_button: Button = %SettingsButton
@onready var save_panel: Control = %SavePanel
@onready var reload_button: Button = %SaveNowButton      # 重新载入
@onready var main_menu_button: Button = %LoadNowButton    # 回到主菜单
@onready var quit_button: Button = %DeleteButton           # 退出游戏
@onready var window_mode_button: Button = %WindowModeButton
@onready var close_button: Button = %CloseButton
@onready var info_label: Label = %InfoLabel
@onready var seed_label: Label = %SeedLabel
@onready var copy_seed_button: Button = %CopySeedButton

var _save_panel_open: bool = false


func _ready() -> void:
	layer = 10
	save_button.pressed.connect(_on_menu_button)
	log_button.pressed.connect(_on_log_button)
	help_button.pressed.connect(_on_help_button)
	situation_button.pressed.connect(_on_situation_button)
	settings_button.pressed.connect(_on_settings_button)
	reload_button.pressed.connect(_on_reload)
	main_menu_button.pressed.connect(_on_main_menu)
	quit_button.pressed.connect(_on_quit_game)
	window_mode_button.pressed.connect(_on_window_mode_pressed)
	close_button.pressed.connect(_toggle_save_panel)
	copy_seed_button.pressed.connect(_on_copy_seed)
	DisplayMode.window_mode_changed.connect(_on_window_mode_changed)
	_update_window_mode_button()
	save_panel.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_F1:
			_toggle_save_panel()
			get_viewport().set_input_as_handled()
		KEY_F2:
			_on_log_button()
			get_viewport().set_input_as_handled()
		KEY_ENTER, KEY_KP_ENTER:
			# _unhandled_input 阶段：按钮/输入框已经优先消费 Enter；
			# 这里只处理"没有 UI 接管"的情况。
			var focus := get_viewport().gui_get_focus_owner()
			if focus is LineEdit or focus is TextEdit:
				return
			_on_log_button()
			get_viewport().set_input_as_handled()
		KEY_F3:
			_on_help_button()
			get_viewport().set_input_as_handled()
		KEY_F5:
			_on_situation_button()
			get_viewport().set_input_as_handled()


## 菜单面板显隐
func _toggle_save_panel() -> void:
	_save_panel_open = not _save_panel_open
	save_panel.visible = _save_panel_open
	if _save_panel_open:
		_refresh_menu_panel()


func _on_window_mode_pressed() -> void:
	DisplayMode.toggle_window_mode()


func _on_window_mode_changed(_is_fullscreen: bool) -> void:
	_update_window_mode_button()


func _update_window_mode_button() -> void:
	if window_mode_button == null:
		return
	window_mode_button.text = "窗口化（F11）" if DisplayMode.is_fullscreen() else "全屏（F11）"


func _on_menu_button() -> void:
	_toggle_save_panel()


func _on_log_button() -> void:
	# 打开日志时关闭详情，避免两个浮层叠在一起
	var detail := get_node_or_null("/root/DetailService")
	if detail != null and detail.has_method("close"):
		detail.close()
	if Log._panel != null:
		Log._panel.toggle_from_shortcut()


func _on_help_button() -> void:
	if Log._help_panel != null:
		Log._help_panel.toggle()


func _on_situation_button() -> void:
	if Log._situation_panel != null:
		Log._situation_panel.toggle()


func _on_settings_button() -> void:
	Log.d("[SystemHUD] 设置功能暂未实现")


# =========================================================
# 菜单面板（重新载入/主菜单/退出）
# =========================================================

## 刷新菜单信息（显示自动存档状态 + 种子）
func _refresh_menu_panel() -> void:
	_update_window_mode_button()
	if SaveManager.has_save():
		var save_data := SaveManager.load_game()
		var ts: String = save_data.get("timestamp", "?")
		var node_id: String = save_data.get("run_state", {}).get("current_node_id", "?")
		var stage: int = int(save_data.get("character_stats", {}).get("stage_index", 0))
		info_label.text = "自动存档：\n时间: %s\n节点: %s\n关卡: %d" % [ts, node_id, stage]
		reload_button.disabled = false
	else:
		info_label.text = "自动存档：无"
		reload_button.disabled = true

	# 当前周目种子
	var seed_text: String = RunManager.get_current_seed_text() if RunManager else ""
	if seed_text.is_empty():
		seed_label.text = "种子：无"
		copy_seed_button.disabled = true
	else:
		seed_label.text = "种子：%s" % seed_text
		copy_seed_button.disabled = false


## 复制当前种子到系统剪贴板
func _on_copy_seed() -> void:
	var seed_text: String = RunManager.get_current_seed_text() if RunManager else ""
	if seed_text.is_empty():
		return
	DisplayServer.clipboard_set(seed_text)
	Log.s("已复制种子：%s" % seed_text, "SYSTEM")


## 重新载入 — 切回主菜单场景让 RunManager.load_saved_run() 恢复
func _on_reload() -> void:
	_save_panel_open = false
	save_panel.visible = false
	if not SaveManager.has_save():
		Log.d("[SystemHUD] 无自动存档可载入")
		return
	# 切回主菜单场景，由玩家点"加载游戏"恢复
	# 或直接调用 RunManager.load_saved_run() 后切到探索场景
	if RunManager.load_saved_run():
		Log.d("[SystemHUD] 已从自动存档重新载入")
	else:
		Log.d("[SystemHUD] 重新载入失败")


## 回到主菜单
func _on_main_menu() -> void:
	_save_panel_open = false
	save_panel.visible = false
	get_tree().change_scene_to_file("res://Scenes/UI/main_menu.tscn")


## 退出游戏
func _on_quit_game() -> void:
	get_tree().quit()
