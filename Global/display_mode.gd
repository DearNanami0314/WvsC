extends Node

# =========================================================
# 显示模式控制（Autoload: DisplayMode）
# 职责：
#   - F11 全局切换全屏 / 窗口化
#   - 给菜单提供 toggle / is_fullscreen
#   - 窗口化时恢复到一个适合桌面的尺寸并居中
# =========================================================

signal window_mode_changed(is_fullscreen: bool)

const WINDOWED_SIZE := Vector2i(1600, 900)
const WINDOWED_MIN := Vector2i(1280, 720)


func _ready() -> void:
	set_process_unhandled_input(true)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	if key.keycode == KEY_F11:
		toggle_window_mode()
		get_viewport().set_input_as_handled()


func is_fullscreen() -> bool:
	var mode := DisplayServer.window_get_mode()
	return mode == DisplayServer.WINDOW_MODE_FULLSCREEN \
		or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


func toggle_window_mode() -> void:
	if is_fullscreen():
		set_windowed()
	else:
		set_fullscreen()


func set_fullscreen() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	window_mode_changed.emit(true)


func set_windowed() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)

	var screen: Vector2i = DisplayServer.screen_get_size()
	var w: int = mini(WINDOWED_SIZE.x, maxi(WINDOWED_MIN.x, screen.x - 80))
	var h: int = mini(WINDOWED_SIZE.y, maxi(WINDOWED_MIN.y, screen.y - 120))
	w = mini(w, screen.x)
	h = mini(h, screen.y)

	DisplayServer.window_set_size(Vector2i(w, h))
	DisplayServer.window_set_position(Vector2i(
		maxi((screen.x - w) / 2, 0),
		maxi((screen.y - h) / 2, 0),
	))
	window_mode_changed.emit(false)
