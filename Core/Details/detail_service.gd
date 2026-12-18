extends CanvasLayer

# =========================================================
# 详情面板服务 (Demo 1.9-P1)
# 职责：
#   - 0.5s 简版 / 2.0s 完整版详情
#   - Tab 固定，Esc 取消固定并关闭
#   - 固定时动态刷新（层数/剩余回合/变牌等）
#   - 屏幕边缘自动翻转
# 说明：
#   - 不暂停游戏
#   - 日志面板可见时 Tab 优先给日志（保留现有日志操作）
#   - 延迟常量集中在这里，后续可改
# =========================================================

const QUICK_DELAY := 0.5
const FULL_DELAY := 2.0
const REFRESH_INTERVAL := 0.25
const PANEL_WIDTH := 380.0
const SCREEN_MARGIN := 8.0
const ANCHOR_GAP := 12.0
const TERM_LINKER := preload("res://Core/Details/term_linker.gd")

var _panel: PanelContainer
var _icon: TextureRect
var _title: Label
var _subtitle: Label
var _type_label: Label
var _scroll: ScrollContainer
var _body: VBoxContainer
var _stats: GridContainer
var _sections: VBoxContainer
var _desc: RichTextLabel
var _footer: Label
var _hint: Label

var _delay_timer: Timer
var _refresh_timer: Timer

var _hover_control: Control = null
var _suppressed_control: Control = null
var _builder: Callable = Callable()
var _current_payload = null
var _anchor_rect := Rect2()
var _stage := 0
var _pinned := false
var _last_show_sig := ""


# =========================================================
# 生命周期
# =========================================================
func _ready() -> void:
	layer = 110
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()

	_delay_timer = Timer.new()
	_delay_timer.one_shot = true
	_delay_timer.timeout.connect(_on_delay_timeout)
	add_child(_delay_timer)

	_refresh_timer = Timer.new()
	_refresh_timer.one_shot = false
	_refresh_timer.wait_time = REFRESH_INTERVAL
	_refresh_timer.timeout.connect(_on_refresh_timeout)
	add_child(_refresh_timer)


# =========================================================
# 公开接口（DetailHover 调用）
# =========================================================
func request(control: Control, builder: Callable) -> void:
	if control == null or not is_instance_valid(control):
		return
	if _pinned:
		return
	if control == _suppressed_control or control == _hover_control:
		return

	_hover_control = control
	_builder = builder
	_anchor_rect = control.get_global_rect()
	_stage = 0
	_last_show_sig = ""
	_hide_panel()
	_delay_timer.start(QUICK_DELAY)


func cancel(control: Control) -> void:
	if control == _suppressed_control:
		_suppressed_control = null
	if control != _hover_control:
		return
	if _pinned:
		return
	_hover_control = null
	_builder = Callable()
	_stage = 0
	_last_show_sig = ""
	_delay_timer.stop()
	_hide_panel()


func close() -> void:
	_delay_timer.stop()
	_refresh_timer.stop()
	if _hover_control != null:
		_suppressed_control = _hover_control
	_hover_control = null
	_builder = Callable()
	_current_payload = null
	_pinned = false
	_last_show_sig = ""
	_hide_panel()


## 悬停控件被释放（卡牌打出/状态图标重建）时，固定面板也必须关闭
func force_close(control: Control) -> void:
	if control == _hover_control or control == _suppressed_control:
		close()
		_suppressed_control = null


func is_pinned() -> bool:
	return _pinned


func is_open() -> bool:
	return _panel != null and _panel.visible


# =========================================================
# 输入：Tab 固定 / Esc 关闭
# =========================================================
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return

	if event.keycode == KEY_ESCAPE:
		if _pinned or (_panel != null and _panel.visible):
			close()
			get_viewport().set_input_as_handled()
		return

	if event.keycode == KEY_TAB:
		if _can_pin() and pin_current():
			get_viewport().set_input_as_handled()


func _can_pin() -> bool:
	if _hover_control == null and (_panel == null or not _panel.visible):
		return false
	if _log_panel_open():
		return false
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return false
	return true


func pin_current() -> bool:
	if _hover_control != null:
		var payload = _call_builder()
		if payload != null:
			_current_payload = payload
	if _current_payload == null:
		return false
	_pinned = true
	_stage = 2
	_delay_timer.stop()
	_show(_current_payload, false)
	_refresh_timer.start()
	return true


func _log_panel_open() -> bool:
	var log = get_node_or_null("/root/Log")
	if log == null:
		return false
	var panel = log.get("_panel")
	return panel != null and panel.has_method("is_open") and panel.is_open()


## 固定态点击术语 → 关闭详情，打开百科文章
func _on_meta_clicked(meta: String) -> void:
	if not _pinned:
		return
	if not meta.begins_with("encyclopedia://"):
		return
	var log = get_node_or_null("/root/Log")
	var help = log.get("_help_panel") if log != null else null
	close()
	if help != null and help.has_method("show_encyclopedia"):
		help.show_encyclopedia(meta)


# =========================================================
# 延迟 / 刷新
# =========================================================
func _on_delay_timeout() -> void:
	if _hover_control == null or not is_instance_valid(_hover_control):
		return
	var payload = _call_builder()
	if payload == null:
		cancel(_hover_control)
		return

	_current_payload = payload
	if _stage == 0:
		_show(payload, true)
		_stage = 1
		_delay_timer.start(maxf(0.0, FULL_DELAY - QUICK_DELAY))
	elif _stage == 1:
		_show(payload, false)
		_stage = 2


func _on_refresh_timeout() -> void:
	if not _pinned:
		return
	var payload = _call_builder()
	if payload == null:
		return
	_current_payload = payload
	_show(payload, false)


func _call_builder():
	if not _builder.is_valid():
		return null
	return _builder.call()


# =========================================================
# UI
# =========================================================
func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.name = "DetailPanel"
	_panel.visible = false
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	add_child(_panel)

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.075, 0.105, 0.97)
	style.border_color = Color(0.35, 0.55, 0.72, 1.0)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 12
	style.content_margin_top = 10
	style.content_margin_right = 12
	style.content_margin_bottom = 10
	_panel.add_theme_stylebox_override("panel", style)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_panel.add_child(vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	vbox.add_child(header)

	_icon = TextureRect.new()
	_icon.custom_minimum_size = Vector2(56, 56)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(_icon)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 2)
	header.add_child(title_box)

	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 18)
	_title.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_box.add_child(_title)

	_subtitle = Label.new()
	_subtitle.add_theme_font_size_override("font_size", 11)
	_subtitle.add_theme_color_override("font_color", Color(0.68, 0.78, 0.88))
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_box.add_child(_subtitle)

	_type_label = Label.new()
	_type_label.add_theme_font_size_override("font_size", 10)
	_type_label.add_theme_color_override("font_color", Color(0.55, 0.68, 0.80))
	title_box.add_child(_type_label)

	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(PANEL_WIDTH, 280)
	_scroll.visible = false
	_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_scroll)

	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_theme_constant_override("separation", 8)
	_scroll.add_child(_body)

	_stats = GridContainer.new()
	_stats.columns = 2
	_stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stats.add_theme_constant_override("h_separation", 10)
	_stats.add_theme_constant_override("v_separation", 4)
	_body.add_child(_stats)

	_sections = VBoxContainer.new()
	_sections.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sections.add_theme_constant_override("separation", 6)
	_body.add_child(_sections)

	_desc = RichTextLabel.new()
	_desc.bbcode_enabled = true
	_desc.fit_content = true
	_desc.scroll_active = false
	_desc.meta_underlined = true
	_desc.add_theme_font_size_override("normal_font_size", 12)
	_desc.add_theme_color_override("default_color", Color(0.86, 0.90, 0.95))
	_desc.mouse_filter = Control.MOUSE_FILTER_PASS
	_desc.meta_clicked.connect(_on_meta_clicked)
	_body.add_child(_desc)

	_footer = Label.new()
	_footer.add_theme_font_size_override("font_size", 9)
	_footer.add_theme_color_override("font_color", Color(0.52, 0.62, 0.72))
	_footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_footer)

	_hint = Label.new()
	_hint.add_theme_font_size_override("font_size", 10)
	_hint.add_theme_color_override("font_color", Color(0.60, 0.78, 0.92))
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_hint)


func _payload_signature(payload, compact: bool) -> String:
	return var_to_str([
		compact, _pinned,
		str(payload.title), str(payload.subtitle), str(payload.type_label),
		str(payload.description), str(payload.footer), str(payload.icon),
		payload.stats, payload.sections,
	])


func _show(payload, compact: bool) -> void:
	if payload == null or _panel == null:
		return
	var sig := _payload_signature(payload, compact)
	if sig == _last_show_sig and _panel.visible:
		return
	_last_show_sig = sig
	var prev_scroll := _scroll.scroll_vertical if _scroll != null else 0

	_title.text = str(payload.title)
	_subtitle.text = str(payload.subtitle)
	_type_label.text = str(payload.type_label)
	_icon.texture = payload.icon
	_icon.visible = payload.icon != null

	_clear(_stats)
	for row in payload.stats:
		var label := Label.new()
		label.text = str(row.get("label", ""))
		label.add_theme_font_size_override("font_size", 11)
		label.add_theme_color_override("font_color", Color(0.62, 0.72, 0.82))
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_stats.add_child(label)

		var value := Label.new()
		value.text = str(row.get("value", ""))
		value.add_theme_font_size_override("font_size", 11)
		value.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0))
		value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		value.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_stats.add_child(value)

	_clear(_sections)
	for section in payload.sections:
		var head := Label.new()
		head.text = str(section.get("title", ""))
		head.add_theme_font_size_override("font_size", 12)
		head.add_theme_color_override("font_color", Color(0.55, 0.78, 0.98))
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_sections.add_child(head)

		for line in section.get("lines", []):
			var text := RichTextLabel.new()
			text.bbcode_enabled = true
			text.fit_content = true
			text.scroll_active = false
			text.meta_underlined = true
			text.add_theme_font_size_override("normal_font_size", 12)
			text.add_theme_color_override("default_color", Color(0.82, 0.87, 0.93))
			text.mouse_filter = Control.MOUSE_FILTER_PASS
			text.text = "· " + TERM_LINKER.link_plain(str(line))
			text.meta_clicked.connect(_on_meta_clicked)
			_sections.add_child(text)

	_desc.text = TERM_LINKER.link_plain(str(payload.description))
	_desc.visible = not _desc.text.strip_edges().is_empty()
	_footer.text = str(payload.footer)

	_scroll.visible = not compact
	_type_label.visible = not compact
	_hint.text = "已固定 · Esc 关闭" if _pinned else "Tab 固定 · 2 秒展开完整详情"
	_set_interactive(_pinned)

	_panel.visible = true
	_panel.reset_size()
	_panel.size = _panel.get_combined_minimum_size()
	if _scroll != null:
		_scroll.scroll_vertical = prev_scroll
	_clamp_position()


func _clear(container: Node) -> void:
	for child in container.get_children():
		child.free()


func _set_interactive(on: bool) -> void:
	var filter := Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE
	_panel.mouse_filter = filter
	_scroll.mouse_filter = filter


func _clamp_position() -> void:
	if _panel == null:
		return
	var screen := get_viewport().get_visible_rect().size
	# 完整面板高度不超过屏幕 62%，超出由 ScrollContainer 承担
	if _scroll.visible:
		_scroll.custom_minimum_size.y = clampf(screen.y * 0.62, 180.0, 560.0)
		_panel.reset_size()
		_panel.size = _panel.get_combined_minimum_size()

	var size := _panel.size
	var pos := Vector2(_anchor_rect.end.x + ANCHOR_GAP, _anchor_rect.position.y)
	if pos.x + size.x > screen.x - SCREEN_MARGIN:
		pos.x = _anchor_rect.position.x - size.x - ANCHOR_GAP
	pos.x = clampf(pos.x, SCREEN_MARGIN, maxf(SCREEN_MARGIN, screen.x - size.x - SCREEN_MARGIN))

	if pos.y + size.y > screen.y - SCREEN_MARGIN:
		pos.y = _anchor_rect.position.y - size.y - SCREEN_MARGIN
	pos.y = clampf(pos.y, SCREEN_MARGIN, maxf(SCREEN_MARGIN, screen.y - size.y - SCREEN_MARGIN))

	_panel.position = pos


func _hide_panel() -> void:
	if _panel != null:
		_panel.visible = false
