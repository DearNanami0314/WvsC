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
@onready var intent_label: Label = $IntentLabel
@onready var status_bar_ui = $StatusBarUI

var _enemy_index: int = -1
var _is_targeted: bool = false
var _life: EnemyLifeComponent


func _ready() -> void:
	Events.enemy_intent_changed.connect(_on_enemy_intent_changed)
	Events.enemy_died.connect(_on_enemy_died)
	# 延迟到帧末查找 LifeComponent（组件在 _ready 后才被 add_child）
	call_deferred("_init_life_component")
	call_deferred("_init_status_bar")


func _init_life_component() -> void:
	var parent := get_parent()
	if parent:
		_life = parent.get_node_or_null("LifeComponent") as EnemyLifeComponent
	if _life:
		_life.hp_changed.connect(_on_hp_changed)
		_update_hp(_life.current_hp, _life.max_hp)
	else:
		hp_label.text = "HP: ?"


func _init_status_bar() -> void:
	# 目标 = 父节点（Enemy_N），其下有 StatusComponent
	if status_bar_ui:
		status_bar_ui.setup(get_parent())


func set_enemy_index(index: int) -> void:
	_enemy_index = index


func _on_enemy_intent_changed(enemy_index: int, action: String, value: int) -> void:
	if enemy_index != _enemy_index or _enemy_index < 0:
		return
	match action:
		"attack":
			intent_label.text = "Attack (%d)" % value
		"defend":
			intent_label.text = "Defend (+%d)" % value
		"might":
			intent_label.text = "威势 %d" % value
		_:
			intent_label.text = action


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


## 敌人死亡：隐藏立绘和 UI
func _on_enemy_died(enemy_index: int) -> void:
	if enemy_index != _enemy_index:
		return
	# 隐藏整个 EnemyUI（含立绘/HP条/意图/时间条）
	visible = false
