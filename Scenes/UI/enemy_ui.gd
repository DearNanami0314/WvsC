class_name EnemyUI
extends Node2D

const DETAIL_HOVER := preload("res://Core/Details/detail_hover.gd")
const ENEMY_DETAIL := preload("res://Core/Details/builders/enemy_detail_builder.gd")
const TARGET_SCREEN_HEIGHT := 220.0
const HP_BAR_WIDTH := 20.0
const HP_BAR_HEIGHT := 2.0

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
var _detail_hover: Control = null


func _ready() -> void:
	Events.enemy_intent_changed.connect(_on_enemy_intent_changed)
	Events.enemy_died.connect(_on_enemy_died)
	_setup_detail_hover()
	# 延迟到帧末查找 LifeComponent（组件在 _ready 后才被 add_child）
	call_deferred("_init_life_component")
	call_deferred("_init_status_bar")


func _setup_detail_hover() -> void:
	if sprite == null:
		return
	if _detail_hover != null and is_instance_valid(_detail_hover):
		remove_child(_detail_hover)
		_detail_hover.queue_free()
		_detail_hover = null
	var size := Vector2(64, 64)
	if sprite.texture != null:
		size = sprite.texture.get_size() * sprite.scale
	size.x = maxf(size.x, 64.0)
	size.y = maxf(size.y, 64.0)
	_detail_hover = Control.new()
	_detail_hover.name = "DetailHover"
	_detail_hover.size = size
	_detail_hover.position = -size * 0.5
	_detail_hover.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_detail_hover)
	DETAIL_HOVER.attach(_detail_hover, func(): return ENEMY_DETAIL.build(get_parent()))


## 按怪物数据换立绘并重排组件；占位图保持不变
func apply_enemy_data(data) -> void:
	if data == null or sprite == null:
		return
	var path := str(data.get("art_path"))
	if path.is_empty():
		return
	if ResourceLoader.exists(path):
		var tex := load(path) as Texture2D
		if tex != null:
			sprite.texture = tex
	_fit_sprite()
	_layout_components()
	_setup_detail_hover()


func _fit_sprite() -> void:
	if sprite == null or sprite.texture == null:
		return
	var parent_scale_y := absf(scale.y)
	if parent_scale_y <= 0.001:
		parent_scale_y = 1.0
	var target_local_height := TARGET_SCREEN_HEIGHT / parent_scale_y
	var tex_height := float(sprite.texture.get_size().y)
	if tex_height <= 0.0:
		return
	var factor := target_local_height / tex_height
	sprite.scale = Vector2(factor, factor)


func _layout_components() -> void:
	if sprite == null or sprite.texture == null:
		return
	var half_h := sprite.texture.get_size().y * sprite.scale.y * 0.5
	hp_bar.position = Vector2(-HP_BAR_WIDTH * 0.5, half_h + 4.0)
	hp_bar.size = Vector2(HP_BAR_WIDTH, HP_BAR_HEIGHT)
	hp_label.position = Vector2(-HP_BAR_WIDTH * 0.5, half_h + 8.0)
	intent_label.position = Vector2(-HP_BAR_WIDTH * 0.5, -half_h - 16.0)
	if status_bar_ui != null:
		status_bar_ui.position = Vector2(-HP_BAR_WIDTH * 0.5, half_h + 18.0)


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
	if not is_visible_in_tree():
		return false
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
	var service = get_tree().root.get_node_or_null("DetailService")
	if service != null and service.has_method("force_close"):
		service.force_close(_detail_hover)
