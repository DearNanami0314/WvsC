class_name GlobalTimeBarUI
extends CanvasLayer

# =========================================================
# 统一时间轴 UI (Demo 1.8-P3)
# 职责：画面上方一条固定 12 格的共享轴
#   - 带「混沌因子」的敌人在轴上有 token
#   - 所有 token 使用同一条轴，起点不同
#   - token 从右(start)向左(0)移动，到 0 触发技能后复位
# =========================================================

const AXIS_LENGTH := 12
const DETAIL_HOVER := preload("res://Core/Details/detail_hover.gd")
const TIME_DETAIL := preload("res://Core/Details/builders/time_axis_token_detail_builder.gd")

@onready var bar: ProgressBar = %Bar
@onready var token_container: Control = %TokenContainer
@onready var hint_label: Label = %HintLabel

# enemy_index → {node: Control, label: Label}
var _tokens: Dictionary = {}


func _ready() -> void:
	layer = 5
	Events.enemy_time_bar_changed.connect(_on_time_bar_changed)
	Events.enemy_time_bar_triggered.connect(_on_time_bar_triggered)
	Events.enemy_died.connect(_on_enemy_died)
	hint_label.text = ""

	bar.max_value = AXIS_LENGTH
	bar.value = AXIS_LENGTH

	# 尝试从 BattleController 获取敌人信息并初始化 token
	call_deferred("_init_tokens")


func _init_tokens() -> void:
	var battle := _find_battle_scene()
	if battle == null:
		return

	var controllers: Array = []
	if battle.has_method("get_enemy_controllers"):
		controllers = battle.get_enemy_controllers()
	elif battle.get("enemy_controllers") != null:
		controllers = battle.get("enemy_controllers")

	for ctrl in controllers:
		if ctrl == null:
			continue
		if not ctrl.get("time_bar_active"):
			continue
		var idx: int = ctrl.get("_enemy_index")
		_add_token(idx, ctrl.get("time_bar_position"), ctrl)

	_refresh_summary()


func _find_battle_scene() -> Node:
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("get_enemy_controllers"):
		return scene
	var root := get_tree().root
	for child in root.get_children():
		if child.has_method("get_enemy_controllers"):
			return child
	return null


## 添加/更新 token
func _add_token(enemy_index: int, position: int, ctrl = null) -> void:
	if not _tokens.has(enemy_index):
		# 创建 token（圆形+序号）
		var token := Control.new()
		token.custom_minimum_size = Vector2(24, 24)
		token.mouse_filter = Control.MOUSE_FILTER_PASS

		var bg := Panel.new()
		bg.custom_minimum_size = Vector2(24, 24)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.9, 0.2, 0.2, 0.9)
		style.corner_radius_top_left = 12
		style.corner_radius_top_right = 12
		style.corner_radius_bottom_right = 12
		style.corner_radius_bottom_left = 12
		bg.add_theme_stylebox_override("panel", style)
		token.add_child(bg)

		var label := Label.new()
		label.text = str(enemy_index)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.size = Vector2(24, 24)
		label.add_theme_color_override("font_color", Color.WHITE)
		label.add_theme_color_override("font_outline_color", Color.BLACK)
		label.add_theme_constant_override("outline_size", 2)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		token.add_child(label)

		token_container.add_child(token)
		_tokens[enemy_index] = {"node": token, "ctrl": ctrl}
		var idx := enemy_index
		DETAIL_HOVER.attach(token, func(): return TIME_DETAIL.build(_controller_for(idx)))

	_update_token_position(enemy_index, position)


func _controller_for(enemy_index: int):
	if _tokens.has(enemy_index) and _tokens[enemy_index].get("ctrl") != null:
		return _tokens[enemy_index].ctrl
	var battle := _find_battle_scene()
	if battle != null and battle.has_method("get_enemy_controllers"):
		var ctrls: Array = battle.get_enemy_controllers()
		if enemy_index >= 0 and enemy_index < ctrls.size():
			return ctrls[enemy_index]
	return null


func _update_token_position(enemy_index: int, position: int) -> void:
	if not _tokens.has(enemy_index):
		return
	var ratio := float(position) / float(AXIS_LENGTH)
	ratio = clamp(ratio, 0.0, 1.0)

	var bar_width := bar.size.x
	var token_size := 24.0
	var x := ratio * (bar_width - token_size)
	var token: Control = _tokens[enemy_index].node
	token.position = Vector2(x, 4)

	# 接近触发时变红
	var bg := token.get_child(0) as Panel
	if bg != null:
		bg.modulate = Color(1.0, 0.2, 0.2) if position <= 3 else Color(1.0, 0.6, 0.3)


func _on_time_bar_changed(enemy_index: int, position: int) -> void:
	if not _tokens.has(enemy_index):
		_add_token(enemy_index, position, _controller_for(enemy_index))
	else:
		_update_token_position(enemy_index, position)
	_refresh_summary()


func _on_time_bar_triggered(enemy_index: int, skill_id: String) -> void:
	if not _tokens.has(enemy_index):
		return
	var token: Control = _tokens[enemy_index].node
	token.modulate = Color(1.0, 0.0, 0.0, 1.0)
	hint_label.text = "敌人%d 触发: %s" % [enemy_index, _skill_name(enemy_index, skill_id)]
	await get_tree().create_timer(0.5).timeout
	token.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_refresh_summary()


func _on_enemy_died(enemy_index: int) -> void:
	if not _tokens.has(enemy_index):
		return
	var token: Control = _tokens[enemy_index].node
	token.queue_free()
	_tokens.erase(enemy_index)
	_refresh_summary()


# =========================================================
# 摘要
# =========================================================

func _refresh_summary() -> void:
	var battle := _find_battle_scene()
	if battle == null or not battle.has_method("get_enemy_controllers"):
		return
	var lines: Array = []
	for ctrl in battle.get_enemy_controllers():
		if ctrl == null or not ctrl.get("time_bar_active"):
			continue
		var idx: int = ctrl.get("_enemy_index")
		var pos: int = ctrl.get("time_bar_position")
		var skill_id := str(ctrl.get("time_bar_skill_id"))
		lines.append("敌人%d · 混沌因子 %d/%d · 下一次「%s」" % [
			idx, pos, AXIS_LENGTH, _skill_name(idx, skill_id)
		])
	hint_label.text = "\n".join(lines)


func _skill_name(enemy_index: int, fallback_id: String) -> String:
	var battle := _find_battle_scene()
	if battle != null and battle.has_method("get_enemy_controllers"):
		var ctrls: Array = battle.get_enemy_controllers()
		if enemy_index >= 0 and enemy_index < ctrls.size():
			var ctrl = ctrls[enemy_index]
			if ctrl != null and ctrl.has_method("get_time_axis_skill_name"):
				var name := str(ctrl.get_time_axis_skill_name())
				if not name.is_empty():
					return name
	return fallback_id
