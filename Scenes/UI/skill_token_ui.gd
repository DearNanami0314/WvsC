class_name SkillTokenUI
extends Control

const DETAIL_HOVER := preload("res://Core/Details/detail_hover.gd")
const SKILL_DETAIL := preload("res://Core/Details/builders/skill_detail_builder.gd")

# =========================================================
# 技能 Token UI
# 职责：承载技能施放入口，并通过状态机处理直接施放/拖拽选敌
# =========================================================

@onready var token_button: Button = %TokenButton
@onready var state_machine = %StateMachine

var current_pattern_type: int = PatternTypes.Type.INVALID
var current_skill_name: String = ""
var current_target_type: String = "none"
var current_cards: Array = []
## 当前选牌满足的牌型候选（>=2 时可右键切换，如同花顺）
var current_candidates: Array = []
var interaction_enabled: bool = false
var is_targeting: bool = false
var _resting_global_position: Vector2 = Vector2.ZERO
var _hovered_enemy_ui: EnemyUI


func _ready() -> void:
	visible = false
	state_machine.setup(self)
	token_button.pressed.connect(_on_token_button_pressed)
	token_button.gui_input.connect(_on_token_button_gui_input)
	Events.skill_preview_updated.connect(_on_skill_preview_updated)
	Events.pattern_candidates_updated.connect(_on_pattern_candidates_updated)
	Events.battle_over_screen_requested.connect(_on_battle_over_screen_requested)
	set_process_input(false)
	DETAIL_HOVER.attach(token_button, func():
		return SKILL_DETAIL.build_from_name(current_skill_name, RunManager.character_stats)
	)


func _input(event: InputEvent) -> void:
	if not is_targeting:
		return

	state_machine.handle_input(event)


func request_cast() -> void:
	state_machine.request_cast()


func set_interaction_enabled(value: bool) -> void:
	interaction_enabled = value
	_update_visibility()


func can_cast_current_skill() -> bool:
	return interaction_enabled and not current_cards.is_empty() and current_target_type != "none"


func get_current_target_type() -> String:
	return current_target_type


func cast_current_skill() -> bool:
	if not can_cast_current_skill():
		return false

	Events.skill_cast_requested.emit(current_cards.duplicate(), _build_target_context())
	return true


func cast_current_skill_to_point(point: Vector2) -> bool:
	if not can_cast_current_skill():
		return false

	var enemy_target: Node = _find_enemy_ui_at_point(point)
	if enemy_target == null:
		return false

	var target_context := _build_target_context()
	_clear_target_highlight()
	target_context["enemy_target"] = enemy_target
	target_context["enemy_targets"] = [enemy_target]
	Events.skill_cast_requested.emit(current_cards.duplicate(), target_context)
	return true


func begin_targeting() -> void:
	if is_targeting:
		return

	_resting_global_position = global_position
	is_targeting = true
	top_level = true
	set_process_input(true)
	token_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	token_button.text = "选择目标（右键取消）"
	_update_target_highlight(get_global_mouse_position())


func end_targeting() -> void:
	is_targeting = false
	top_level = false
	global_position = _resting_global_position
	set_process_input(false)
	token_button.mouse_filter = Control.MOUSE_FILTER_PASS
	_clear_target_highlight()
	_update_token_text()


func update_drag_position(point: Vector2) -> void:
	if not is_targeting:
		return

	global_position = point - size * 0.5
	_update_target_highlight(point)


func _on_skill_preview_updated(pattern_type: int, skill_name: String, target_type: String, cards: Array) -> void:
	current_pattern_type = pattern_type
	current_skill_name = skill_name
	current_target_type = target_type
	current_cards = cards.duplicate()
	_update_token_text()
	_update_visibility()


func _on_pattern_candidates_updated(candidates: Array) -> void:
	current_candidates = candidates.duplicate()


func _on_token_button_pressed() -> void:
	if current_target_type == "single_enemy":
		return

	request_cast()


func _on_token_button_gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton) or not event.pressed:
		return

	# 右键：优先主动型单张的特殊/通用切换；否则多牌型候选切换
	if event.button_index == MOUSE_BUTTON_RIGHT:
		if current_cards.size() == 1:
			var card := current_cards[0] as CardData
			if card and card.special and card.special.has_active():
				Events.skill_toggle_requested.emit()
				accept_event()
				return
		if current_candidates.size() >= 2:
			Events.pattern_toggle_requested.emit()
			accept_event()
			return
		return

	# 左键施放（仅限 single_enemy 目标类型时走拖拽流程）
	if event.button_index == MOUSE_BUTTON_LEFT:
		if current_target_type != "single_enemy":
			return
		request_cast()
		accept_event()


func _on_battle_over_screen_requested(_text: String, _type) -> void:
	end_targeting()
	set_interaction_enabled(false)


func _update_visibility() -> void:
	visible = can_cast_current_skill()
	token_button.disabled = not can_cast_current_skill()
	# token容器不拦截；按钮使用PASS避免覆盖手牌时吞事件
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	token_button.mouse_filter = Control.MOUSE_FILTER_PASS
	if not visible:
		var service = get_tree().root.get_node_or_null("DetailService")
		if service != null and service.has_method("force_close"):
			service.force_close(token_button)


func _update_token_text() -> void:
	var skill_text := current_skill_name if not current_skill_name.is_empty() else "无"
	var action_text := "拖拽" if current_target_type == "single_enemy" else "点击"

	# 切换提示：主动型单张 或 多牌型候选
	var toggle_hint := ""
	if current_cards.size() == 1:
		var card := current_cards[0] as CardData
		if card and card.special and card.special.has_active():
			toggle_hint = "\n右键切换"
	if toggle_hint.is_empty() and current_candidates.size() >= 2:
		toggle_hint = "\n右键切换牌型"

	token_button.text = "%s施放\n%s%s" % [action_text, skill_text, toggle_hint]


func _update_target_highlight(point: Vector2) -> void:
	var next_target = _find_enemy_ui_at_point(point)
	if next_target == _hovered_enemy_ui:
		return

	if _hovered_enemy_ui != null:
		_hovered_enemy_ui.set_targeted(false)

	_hovered_enemy_ui = next_target
	if _hovered_enemy_ui != null:
		_hovered_enemy_ui.set_targeted(true)


func _clear_target_highlight() -> void:
	if _hovered_enemy_ui != null:
		_hovered_enemy_ui.set_targeted(false)
		_hovered_enemy_ui = null


func _build_target_context() -> Dictionary:
	var target_context := {
		"pattern_type": current_pattern_type,
		"skill_name": current_skill_name,
		"target_type": current_target_type,
	}

	# 主动型牌：传递当前显示的是特殊还是通用技能
	if current_cards.size() == 1:
		var card := current_cards[0] as CardData
		if card and card.special and card.special.has_active():
			# 当前技能名匹配特殊技能名 → 用特殊；否则用通用
			var is_special := current_skill_name == card.special.active_label
			target_context["use_special"] = is_special

	match current_target_type:
		"player":
			target_context["player_target"] = "player"
		"all_enemies":
			target_context["enemy_targets"] = _get_enemy_ui_nodes()

	return target_context


func _get_enemy_ui_nodes() -> Array:
	var scene := get_tree().current_scene
	if scene == null:
		return []

	var result: Array = []
	_collect_enemy_ui_nodes(scene, result)
	return result


func _collect_enemy_ui_nodes(node: Node, result: Array) -> void:
	for child in node.get_children():
		if child is EnemyUI:
			result.append(child)
		_collect_enemy_ui_nodes(child, result)


func _find_enemy_ui_at_point(point: Vector2):
	var enemy_uis: Array = _get_enemy_ui_nodes()
	# 倒序检查，重叠时优先选中最上层的存活敌人
	for i in range(enemy_uis.size() - 1, -1, -1):
		var enemy_ui = enemy_uis[i]
		if enemy_ui.contains_global_point(point):
			return enemy_ui

	return null
