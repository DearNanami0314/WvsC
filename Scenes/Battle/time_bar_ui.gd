class_name TimeBarUI
extends ProgressBar

# =========================================================
# 时间条 UI (Demo 0.95)
# 职责：监听 Events.enemy_time_bar_changed，显示敌人倒计时
# 倒计时模型：start → 0，到 0 触发技能后复位
# =========================================================

var _enemy_index: int = -1
var _max_value: int = 10


func _ready() -> void:
	Events.enemy_time_bar_changed.connect(_on_time_bar_changed)
	Events.enemy_time_bar_triggered.connect(_on_time_bar_triggered)
	max_value = float(_max_value)
	value = float(_max_value)
	visible = false


func setup(enemy_index: int, start_value: int) -> void:
	_enemy_index = enemy_index
	_max_value = start_value
	max_value = float(start_value)
	value = float(start_value)
	visible = true


func _on_time_bar_changed(enemy_index: int, position: int) -> void:
	if enemy_index != _enemy_index:
		return
	value = float(position)
	visible = true

	# 接近 0 时变红警告
	if position <= 3:
		modulate = Color(1.0, 0.3, 0.3, 1.0)
	else:
		modulate = Color(1.0, 0.85, 0.3, 1.0)


func _on_time_bar_triggered(enemy_index: int, _skill_id: String) -> void:
	if enemy_index != _enemy_index:
		return
	# 触发时闪烁效果
	modulate = Color(1.0, 0.0, 0.0, 1.0)
	await get_tree().create_timer(0.3).timeout
	modulate = Color(1.0, 0.85, 0.3, 1.0)
