class_name GlobalTimeBarUI
extends CanvasLayer

# =========================================================
# 统一时间条 UI
# 职责：画面上方统一进度条，每个敌人 token 在上面移动
# token 从右(start)向左(0)移动，到 0 触发技能后复位
# =========================================================

@onready var bar: ProgressBar = %Bar
@onready var token_container: Control = %TokenContainer
@onready var hint_label: Label = %HintLabel

# enemy_index → {node: Control, label: Label}
var _tokens: Dictionary = {}
# enemy_index → start_value (用于计算位置比例)
var _start_values: Dictionary = {}


func _ready() -> void:
	layer = 5
	Events.enemy_time_bar_changed.connect(_on_time_bar_changed)
	Events.enemy_time_bar_triggered.connect(_on_time_bar_triggered)
	Events.enemy_died.connect(_on_enemy_died)
	hint_label.text = ""

	# 尝试从 BattleController 获取敌人信息并初始化 token
	call_deferred("_init_tokens")


func _init_tokens() -> void:
	var battle := get_tree().current_scene
	if battle == null:
		# 可能是 autoload 树结构，向上查
		battle = _find_battle_scene()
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
		_add_token(idx, ctrl.get("time_bar_start"), ctrl.get("time_bar_position"))


func _find_battle_scene() -> Node:
	var root := get_tree().root
	for child in root.get_children():
		if child.has_method("get_enemy_controllers"):
			return child
	return null


## 添加/更新 token
func _add_token(enemy_index: int, start_val: int, position: int) -> void:
	_start_values[enemy_index] = start_val

	if not _tokens.has(enemy_index):
		# 创建 token（圆形+序号）
		var token := Control.new()
		token.custom_minimum_size = Vector2(24, 24)
		token.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var bg := Panel.new()
		bg.custom_minimum_size = Vector2(24, 24)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# 红色圆形背景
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
		_tokens[enemy_index] = {"node": token}

	# 更新位置
	_update_token_position(enemy_index, position)


func _update_token_position(enemy_index: int, position: int) -> void:
	if not _tokens.has(enemy_index):
		return
	var start_val: int = _start_values.get(enemy_index, 10)
	if start_val <= 0:
		return
	var ratio := float(position) / float(start_val)
	ratio = clamp(ratio, 0.0, 1.0)

	var bar_width := bar.size.x
	var token_size := 24.0
	var x := ratio * (bar_width - token_size)
	var token: Control = _tokens[enemy_index].node
	token.position = Vector2(x, 4)

	# 接近触发时变红
	if position <= 3:
		(_tokens[enemy_index].node.get_child(0) as Panel).modulate = Color(1.0, 0.2, 0.2)
	else:
		(_tokens[enemy_index].node.get_child(0) as Panel).modulate = Color(1.0, 0.6, 0.3)


func _on_time_bar_changed(enemy_index: int, position: int) -> void:
	if not _tokens.has(enemy_index):
		# 动态添加（可能 _init_tokens 时还没准备好）
		var start_val := position
		if start_val > 0:
			_add_token(enemy_index, start_val, position)
		return
	_update_token_position(enemy_index, position)


func _on_time_bar_triggered(enemy_index: int, skill_id: String) -> void:
	if not _tokens.has(enemy_index):
		return
	# 闪烁红色
	var token: Control = _tokens[enemy_index].node
	token.modulate = Color(1.0, 0.0, 0.0, 1.0)
	hint_label.text = "敌人%d 触发: %s" % [enemy_index, skill_id]
	await get_tree().create_timer(0.5).timeout
	token.modulate = Color(1.0, 1.0, 1.0, 1.0)
	hint_label.text = ""


func _on_enemy_died(enemy_index: int) -> void:
	if not _tokens.has(enemy_index):
		return
	var token: Control = _tokens[enemy_index].node
	token.queue_free()
	_tokens.erase(enemy_index)