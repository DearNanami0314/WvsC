class_name EnemyTraitBar
extends Node2D

# =========================================================
# 敌人词条标签 (Demo 1.8-P1)
# 职责：在敌人头顶牌条上方显示词条名（1:1 缩放）
#   - 由 EnemyTraitComponent.get_labels() 提供文本
#   - tooltip 显示每条词条的描述
# =========================================================

const LABEL_WIDTH := 320.0
const LABEL_HEIGHT := 26.0
const DETAIL_HOVER := preload("res://Core/Details/detail_hover.gd")
const TRAIT_DETAIL := preload("res://Core/Details/builders/trait_detail_builder.gd")
const TRAIT_DATA := preload("res://CustomResources/enemy_trait_data.gd")

var _label: RichTextLabel = null
var _enemy_index: int = -1
var _component = null


func _ready() -> void:
	z_index = 55
	_reposition()
	Events.enemy_died.connect(_on_enemy_died)


## 由 BattleController / EnemyTraitComponent 调用
func setup(component, enemy_index: int) -> void:
	_enemy_index = enemy_index
	_component = component
	_ensure_label()
	var entries: Array = component.get_label_entries() if component != null else []
	_label.text = _build_bbcode(entries)
	visible = not entries.is_empty()
	var plain: Array = []
	for e in entries:
		plain.append(str(e.get("label", "")))
	Log.d("[EnemyTraitBar] %s 显示词条: %s" % [name, "   ".join(plain)])


func _ensure_label() -> void:
	if _label != null:
		return
	_label = RichTextLabel.new()
	_label.position = Vector2(-LABEL_WIDTH * 0.5, 0.0)
	_label.size = Vector2(LABEL_WIDTH, LABEL_HEIGHT)
	_label.custom_minimum_size = Vector2(LABEL_WIDTH, LABEL_HEIGHT)
	_label.bbcode_enabled = true
	_label.fit_content = true
	_label.scroll_active = false
	_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_label.add_theme_font_size_override("normal_font_size", 18)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	_label.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_label)
	if not Engine.is_editor_hint():
		DETAIL_HOVER.attach(_label, func():
			if _component != null and _component.has_method("get_enemy_data"):
				return TRAIT_DETAIL.build_all(_component.get_enemy_data())
			return null
		)


func _build_bbcode(entries: Array) -> String:
	var parts: Array = []
	for e in entries:
		var text := str(e.get("label", "")).replace("[", "[lb]")
		var color := TRAIT_DATA.rarity_color(int(e.get("rarity", 0))).to_html(false)
		parts.append("[color=#%s]%s[/color]" % [color, text])
	return "[center]" + "   ".join(parts) + "[/center]"


## 与 EnemyCardBar 相同的定位基准，再向上让出「计划」标签的位置
func _reposition() -> void:
	var enemy := get_parent()
	if enemy == null:
		return
	var ui := enemy.get_node_or_null("EnemyUI")
	if ui == null:
		return
	var sprite := ui.get_node_or_null("Sprite")
	var half_h := 0.0
	if sprite != null and sprite.texture != null:
		half_h = sprite.texture.get_size().y * sprite.scale.y * 0.5 * ui.scale.y
	# 牌条在 -half_h-34；计划标签在 -half_h-140；词条标签再往上
	position = ui.position + Vector2(0, -half_h - 176)


## 立绘换图后由 BattleController 刷新位置
func refresh_position() -> void:
	_reposition()


func _on_enemy_died(index: int) -> void:
	if index == _enemy_index:
		visible = false
		var service = get_tree().root.get_node_or_null("DetailService")
		if service != null and service.has_method("force_close"):
			service.force_close(_label)
