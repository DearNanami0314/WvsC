class_name EnemyUI
extends Node2D

# =========================================================
# 敌方单位显示（Demo 0.2 + P0 修复：改为信号驱动）
# 职责：
#   - 显示敌方立绘 / HP 条 / HP 数值
#   - 监听 DefeatRule.enemy_hp_changed 信号刷新 UI
# =========================================================

# -------------------------
# @export 变量
# -------------------------
@export var defeat_rule: DefeatRule : set = set_defeat_rule

# -------------------------
# @onready 节点引用
# -------------------------
@onready var sprite: Sprite2D = $Sprite
@onready var hp_bar: ProgressBar = $HPBar
@onready var hp_label: Label = $HPLabel

var _is_targeted: bool = false


# =========================================================
# 生命周期
# =========================================================

func _ready() -> void:
	if defeat_rule:
		_connect_signals()
		_update_hp(defeat_rule.enemy_hp, defeat_rule.initial_enemy_hp)


# =========================================================
# Setter 方法
# =========================================================

func set_defeat_rule(value: DefeatRule) -> void:
	if defeat_rule and defeat_rule.enemy_hp_changed.is_connected(_on_enemy_hp_changed):
		defeat_rule.enemy_hp_changed.disconnect(_on_enemy_hp_changed)
	
	defeat_rule = value
	
	if is_node_ready() and defeat_rule:
		_connect_signals()
		_update_hp(defeat_rule.enemy_hp, defeat_rule.initial_enemy_hp)


# =========================================================
# 内部实现
# =========================================================

func _connect_signals() -> void:
	if defeat_rule and not defeat_rule.enemy_hp_changed.is_connected(_on_enemy_hp_changed):
		defeat_rule.enemy_hp_changed.connect(_on_enemy_hp_changed)


func _update_hp(current: int, maximum: int) -> void:
	hp_bar.max_value = maximum
	hp_bar.value = current
	hp_label.text = "HP: %d/%d" % [current, maximum]


func contains_global_point(point: Vector2) -> bool:
	if sprite == null or sprite.texture == null:
		return false

	var local_point := sprite.to_local(point)
	return sprite.get_rect().has_point(local_point)


func set_targeted(value: bool) -> void:
	if _is_targeted == value:
		return

	_is_targeted = value
	if _is_targeted:
		sprite.modulate = Color(1.25, 1.25, 0.85, 1.0)
	else:
		sprite.modulate = Color(1, 1, 1, 1)


# =========================================================
# 信号回调
# =========================================================

func _on_enemy_hp_changed(current: int, maximum: int) -> void:
	_update_hp(current, maximum)
