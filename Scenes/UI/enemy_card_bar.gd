class_name EnemyCardBar
extends Node2D

# =========================================================
# 敌人牌条 / 威势格 (Demo 1.4 怪物牌型机制)
# 职责：在敌人头顶显示"威势"个格子，并可视化怪物出招过程：
#   1. begin_turn(might)  → 生成 might 个空格子
#   2. add_card(card)     → 抽牌依次填满格子
#   3. highlight_pattern(cards) → 把即将触发的牌型移到最前并高亮，其余后移
#   4. show_skill_name(name) → 显示技能名
#   5. consume_pattern(cards) → 结算后移除该牌型，剩余前移
# 挂在 Enemy 根节点下，自身缩放保持 1:1，位置在 _ready 中相对 EnemyUI 计算
# =========================================================

const SLOT_SIZE := Vector2(46, 62)
const SLOT_GAP := 6.0
const SKILL_LABEL_OFFSET := Vector2(0, -78)
const PLAN_LABEL_OFFSET := Vector2(0, -106)

const COLOR_EMPTY := Color(0.12, 0.1, 0.16, 0.85)
const COLOR_FILLED := Color(0.22, 0.2, 0.3, 0.98)
const COLOR_HIGHLIGHT := Color(0.75, 0.55, 0.15, 1.0)
const COLOR_BORDER := Color(0.5, 0.45, 0.6, 1.0)

var _slots: Array = []        # Array[Control]
var _slot_cards: Array = []   # Array[CardData or null]
var _skill_label: Label = null
var _plan_label: Label = null


func _ready() -> void:
	_reposition()
	z_index = 50


# =========================================================
# 公开接口
# =========================================================

## 开始一个回合：按威势生成空格子
func begin_turn(might: int) -> void:
	_clear_slots()
	for _i in range(maxi(might, 0)):
		var slot := _make_slot()
		add_child(slot)
		_slots.append(slot)
		_slot_cards.append(null)
	_apply_layout_instant()
	hide_skill_name()
	visible = true


## 抽一张牌填入下一个空格子
func add_card(card) -> void:
	var idx := _slot_cards.find(null)
	if idx < 0:
		return
	_slot_cards[idx] = card
	_update_slot_content(idx)
	var slot: Control = _slots[idx]
	slot.modulate.a = 0.0
	slot.scale = Vector2(0.6, 0.6)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(slot, "modulate:a", 1.0, 0.16)
	tw.tween_property(slot, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tw.finished


## 把即将触发的牌型移到最前并高亮，其余后移
func highlight_pattern(cards: Array) -> void:
	if cards.is_empty():
		return
	var front: Array = []
	for c in cards:
		front.append(c)
	var back: Array = []
	for c in _slot_cards:
		if c != null and not _is_in(front, c):
			back.append(c)
	var new_order: Array = front.duplicate()
	new_order.append_array(back)
	while new_order.size() < _slot_cards.size():
		new_order.append(null)
	_slot_cards = new_order
	_apply_layout_instant()
	# 高亮前 |cards| 个
	for i in range(_slots.size()):
		_set_slot_highlight(i, i < front.size())
	await _tween_layout()


## 显示技能名（淡入并保持，直到结算完成）
func show_skill_name(skill_name: String) -> void:
	_ensure_skill_label()
	_skill_label.text = skill_name
	_skill_label.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_skill_label, "modulate:a", 1.0, 0.15)


func hide_skill_name() -> void:
	if _skill_label != null:
		_skill_label.modulate.a = 0.0


## 显示行动计划（技能名序列），玩家回合期间持续可见
func show_plan(plan_text: String) -> void:
	_ensure_plan_label()
	if plan_text.is_empty():
		_plan_label.visible = false
		return
	_plan_label.text = "计划：" + plan_text
	_plan_label.visible = true
	_plan_label.modulate.a = 1.0


func hide_plan() -> void:
	if _plan_label != null:
		_plan_label.visible = false


## 结算后移除该牌型，剩余前移
func consume_pattern(cards: Array) -> void:
	hide_skill_name()
	var kept: Array = []
	for c in _slot_cards:
		if c != null and not _is_in(cards, c):
			kept.append(c)
	while kept.size() < _slot_cards.size():
		kept.append(null)
	_slot_cards = kept
	_apply_layout_instant()
	await _tween_layout()


## 回合结束：清空
func end_turn() -> void:
	hide_skill_name()
	hide_plan()


## 隐藏牌条（敌人死亡时调用）
func hide_bar() -> void:
	hide_skill_name()
	hide_plan()
	_clear_slots()
	visible = false


# =========================================================
# 内部
# =========================================================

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
	position = ui.position + Vector2(0, -half_h - 34)


## 立绘换图后由 BattleController 刷新位置
func refresh_position() -> void:
	_reposition()


func _make_slot() -> Control:
	var slot := Control.new()
	slot.custom_minimum_size = SLOT_SIZE
	slot.size = SLOT_SIZE
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var bg := ColorRect.new()
	bg.name = "BG"
	bg.color = COLOR_EMPTY
	bg.size = SLOT_SIZE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(bg)

	var border := ColorRect.new()
	border.name = "Border"
	border.color = COLOR_BORDER
	border.size = SLOT_SIZE
	border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(border)

	var inner := ColorRect.new()
	inner.name = "Inner"
	inner.position = Vector2(2, 2)
	inner.size = SLOT_SIZE - Vector2(4, 4)
	inner.color = COLOR_EMPTY
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(inner)

	var lbl := Label.new()
	lbl.name = "Text"
	lbl.position = Vector2(2, 2)
	lbl.size = SLOT_SIZE - Vector2(4, 4)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_color_override("font_color", Color(0.95, 0.93, 1.0, 1))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(lbl)
	return slot


func _update_slot_content(index: int) -> void:
	if index < 0 or index >= _slots.size():
		return
	var card = _slot_cards[index]
	var slot: Control = _slots[index]
	var lbl := slot.get_node_or_null("Text") as Label
	if lbl:
		if card != null and card is CardData:
			lbl.text = (card as CardData).get_short_text()
		else:
			lbl.text = ""
	_set_slot_highlight(index, false)


func _set_slot_highlight(index: int, on: bool) -> void:
	if index < 0 or index >= _slots.size():
		return
	var slot: Control = _slots[index]
	var inner := slot.get_node_or_null("Inner") as ColorRect
	if inner == null:
		return
	var filled: bool = _slot_cards[index] != null
	if on:
		inner.color = COLOR_HIGHLIGHT
	elif filled:
		inner.color = COLOR_FILLED
	else:
		inner.color = COLOR_EMPTY


func _apply_layout_instant() -> void:
	for i in range(_slots.size()):
		var slot: Control = _slots[i]
		slot.position = _slot_pos(i)
		_update_slot_content(i)


func _tween_layout() -> void:
	var tw := create_tween().set_parallel(true)
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for i in range(_slots.size()):
		var slot: Control = _slots[i]
		tw.tween_property(slot, "position", _slot_pos(i), 0.22)
	await tw.finished


func _slot_pos(i: int) -> Vector2:
	var n := _slots.size()
	var total_w := n * SLOT_SIZE.x + maxf(0.0, n - 1) * SLOT_GAP
	return Vector2(i * (SLOT_SIZE.x + SLOT_GAP) - total_w * 0.5, 0)


func _clear_slots() -> void:
	for s in _slots:
		if is_instance_valid(s):
			s.queue_free()
	_slots.clear()
	_slot_cards.clear()


func _ensure_skill_label() -> void:
	if _skill_label != null and is_instance_valid(_skill_label):
		return
	_skill_label = Label.new()
	_skill_label.name = "SkillLabel"
	_skill_label.position = SKILL_LABEL_OFFSET - Vector2(90, 0)
	_skill_label.size = Vector2(180, 30)
	_skill_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_skill_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_skill_label.add_theme_font_size_override("font_size", 20)
	_skill_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35, 1))
	_skill_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 1))
	_skill_label.add_theme_constant_override("shadow_offset_x", 1)
	_skill_label.add_theme_constant_override("shadow_offset_y", 1)
	_skill_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_label.modulate.a = 0.0
	add_child(_skill_label)


func _is_in(arr: Array, item) -> bool:
	for a in arr:
		if a == item:
			return true
	return false


func _ensure_plan_label() -> void:
	if _plan_label != null and is_instance_valid(_plan_label):
		return
	_plan_label = Label.new()
	_plan_label.name = "PlanLabel"
	_plan_label.position = PLAN_LABEL_OFFSET - Vector2(150, 0)
	_plan_label.size = Vector2(300, 30)
	_plan_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_plan_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_plan_label.add_theme_font_size_override("font_size", 16)
	_plan_label.add_theme_color_override("font_color", Color(0.7, 0.9, 1.0, 1))
	_plan_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 1))
	_plan_label.add_theme_constant_override("shadow_offset_x", 1)
	_plan_label.add_theme_constant_override("shadow_offset_y", 1)
	_plan_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plan_label.visible = false
	add_child(_plan_label)
