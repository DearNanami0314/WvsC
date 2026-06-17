class_name EnemyUI
extends Node2D

# =========================================================
# 敌方单位显示 (Demo 0.8)
# 职责：显示敌方立绘 / HP 条 / HP 数值
#       监听父节点的 EnemyLifeComponent.hp_changed 信号刷新 UI
# =========================================================

@onready var sprite: Sprite2D = $Sprite
@onready var hp_bar: ProgressBar = $HPBar
@onready var hp_label: Label = $HPLabel

var _is_targeted: bool = false
var _life: EnemyLifeComponent


func _ready() -> void:
	# 查找父节点或同级的 LifeComponent
	var parent := get_parent()
	if parent:
		_life = parent.get_node_or_null("LifeComponent") as EnemyLifeComponent
	if _life:
		_life.hp_changed.connect(_on_hp_changed)
		_update_hp(_life.current_hp, _life.max_hp)
	else:
		hp_label.text = "HP: ?"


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
	sprite.modulate = Color(1.25, 1.25, 0.85, 1.0) if _is_targeted else Color(1, 1, 1, 1)


func _on_hp_changed(current: int, _max_hp: int) -> void:
	_update_hp(current, _life.max_hp)
