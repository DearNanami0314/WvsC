class_name CompanionView
extends Node2D

# =========================================================
# 随从战斗立绘 (Demo 1.8-P5)
# 职责：在玩家角色旁显示当前出战随从的贴图
# 约定：只做表现；不显示血量、不提供牌/技能、不参与伤害结算
# =========================================================

const COMPANION_SERVICE := preload("res://Core/Companions/companion_service.gd")
const DETAIL_HOVER := preload("res://Core/Details/detail_hover.gd")
const COMPANION_DETAIL := preload("res://Core/Details/builders/companion_detail_builder.gd")
const DISPLAY_HEIGHT := 120.0

@onready var _sprite: Sprite2D = $Sprite

var _stats = null
var _hover_area: Control = null


# =========================================================
# 生命周期
# =========================================================

func _ready() -> void:
	Events.companion_changed.connect(_on_companion_changed)
	if _stats == null and RunManager != null:
		_stats = RunManager.character_stats
	_hover_area = Control.new()
	_hover_area.name = "DetailHover"
	_hover_area.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_hover_area)
	DETAIL_HOVER.attach(_hover_area, func(): return COMPANION_DETAIL.build_active(_stats))
	refresh()


# =========================================================
# 公开接口
# =========================================================

func setup(stats) -> void:
	_stats = stats
	refresh()


func refresh() -> void:
	var data = COMPANION_SERVICE.get_active(_stats)
	var icon_path := str(data.icon_path).strip_edges() if data != null else ""
	if icon_path.is_empty():
		_hide_companion()
		return

	var tex = load(icon_path)
	if not (tex is Texture2D):
		_hide_companion()
		return

	_sprite.texture = tex
	var scale_factor := DISPLAY_HEIGHT / maxf(float(tex.get_height()), 1.0)
	_sprite.scale = Vector2(scale_factor, scale_factor)
	visible = true
	if _hover_area != null:
		var display_size: Vector2 = (tex as Texture2D).get_size() * scale_factor
		_hover_area.size = display_size
		_hover_area.position = -display_size * 0.5
		_hover_area.visible = true


# =========================================================
# 内部实现
# =========================================================

func _hide_companion() -> void:
	_sprite.texture = null
	visible = false
	if _hover_area != null:
		_hover_area.visible = false
	var service = get_tree().root.get_node_or_null("DetailService")
	if service != null and service.has_method("force_close"):
		service.force_close(_hover_area)


func _on_companion_changed(_companion_id: String) -> void:
	refresh()
