class_name LogPanel
extends CanvasLayer

# =========================================================
# 日志面板 UI
# 职责：全屏半透明覆盖层，显示日志 + 输入指令
# 按键：Enter/F2 或点击「日志」按钮显隐 | Tab 切换简略/详细 | 滚轮滚动
# =========================================================

@onready var root: Control = $Root
@onready var bg: ColorRect = %BG
@onready var mode_label: Label = %ModeLabel
@onready var log_text: RichTextLabel = %LogText
@onready var cmd_input: LineEdit = %CmdInput

var _is_visible: bool = false
var _detailed_mode: bool = true  # 默认详细模式，确保有内容显示
var _is_refreshing: bool = false  # 防止 _refresh→Log.d→log_updated→_refresh 递归


func _ready() -> void:
	layer = 100
	root.visible = false
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Log.log_updated.connect(_on_log_updated)
	cmd_input.text_submitted.connect(_on_cmd_submitted)
	_update_mode_label()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed:
		return

	# Escape：隐藏面板
	if event.keycode == KEY_ESCAPE and _is_visible:
		_set_visible(false)
		get_viewport().set_input_as_handled()
		return


## _input 优先于 _gui_input / _unhandled_input 触发
## 用于 Tab 键拦截：LineEdit grab_focus 后会吞掉 Tab（默认用于焦点切换）
## 必须用 _input 抢在 Control 默认行为之前处理
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed:
		return
	if event.keycode == KEY_TAB and _is_visible:
		_detailed_mode = not _detailed_mode
		_update_mode_label()
		_refresh()
		get_viewport().set_input_as_handled()
		return


func _on_log_updated() -> void:
	if _is_visible and not _is_refreshing:
		_refresh()


func _on_cmd_submitted(text: String) -> void:
	if text.strip_edges().is_empty():
		_set_visible(false)
		return
	Log.command(text)
	cmd_input.clear()


func _set_visible(v: bool) -> void:
	_is_visible = v
	# 直接控制 Root 的 visible，隐藏所有子节点（含容器）
	root.visible = v


func is_open() -> bool:
	return _is_visible


## 外部快捷键调用（F2 / 系统HUD日志按钮）
func toggle_from_shortcut() -> void:
	if _is_visible:
		_set_visible(false)
	else:
		_set_visible(true)
		_refresh()
		cmd_input.grab_focus()


func _refresh() -> void:
	if _is_refreshing:
		return
	_is_refreshing = true

	var entries: Array = Log.get_detail_entries() if _detailed_mode else Log.get_simple_entries()
	var lines: PackedStringArray = PackedStringArray()
	for entry in entries:
		lines.append(_format_entry(entry))
	log_text.clear()
	var joined := "\n".join(lines)
	log_text.append_text(joined)
	# 滚动到底部（最新）
	await get_tree().process_frame
	log_text.scroll_to_line(log_text.get_line_count())

	_is_refreshing = false


func _format_entry(entry: Dictionary) -> String:
	var ts: String = entry.get("timestamp", "")
	var cat: String = entry.get("category", "")
	var msg: String = entry.get("message", "")
	# 纯文本格式（不使用BBCode，确保内容一定能显示）
	if _detailed_mode:
		return "[%s] %s" % [ts, msg]
	else:
		return "[%s] (%s) %s" % [ts, cat, msg]


## 转义 BBCode 特殊字符（保留备用，当前 bbcode_enabled=false 不需要）
func _escape_bbcode(text: String) -> String:
	return text.replace("[", "[lb]").replace("]", "[rb]")


func _category_color(cat: String) -> String:
	match cat:
		"TURN":
			return "cyan"
		"HAND":
			return "green"
		"SKILL":
			return "yellow"
		"STATUS":
			return "magenta"
		"DAMAGE":
			return "orange"
		"DEATH":
			return "red"
		"RESULT":
			return "gold"
		_:
			return "white"


func _update_mode_label() -> void:
	if _detailed_mode:
		mode_label.text = "[详细模式] Tab→简略 | ESC关闭"
	else:
		mode_label.text = "[简略模式] Tab→详细 | ESC关闭"
