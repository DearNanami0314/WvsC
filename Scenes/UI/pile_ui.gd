class_name PileUI
extends Control

const CARD_UI_SCENE := preload("res://Scenes/CardUI/card_ui.tscn")
const CARD_VISUAL_SIZE := Vector2(115, 180)

enum PileType {
	DRAW,
	DISCARD,
}

@export var pile_type: PileType = PileType.DRAW
@export var max_visible_cards: int = 20

@onready var title_label: Label = %TitleLabel
@onready var pile_back: TextureRect = %PileBack
@onready var card_stack: Control = %CardStack
@onready var count_label: Label = %CountLabel

var _hand_ui: HandUI
var _discard_queue: Array[CardData] = []
var _is_processing_discard_queue: bool = false


func _ready() -> void:
	if pile_type == PileType.DRAW:
		title_label.text = "就绪牌堆"
		Events.card_drawn.connect(_on_card_drawn)
		Events.deck_count_changed.connect(_on_deck_count_changed)
		card_stack.visible = false
	else:
		title_label.text = "弃牌堆"
		Events.card_discarded.connect(_on_card_discarded)
		Events.deck_count_changed.connect(_on_deck_count_changed)
		Events.card_transformed.connect(_on_card_transformed)
		card_stack.visible = true

	_update_count_label(0)


func setup(hand_ui: HandUI) -> void:
	_hand_ui = hand_ui


func _on_deck_count_changed(draw_count: int, discard_count: int) -> void:
	if pile_type == PileType.DRAW:
		_update_count_label(draw_count)
		return

	_update_count_label(discard_count)


func _on_card_drawn(card_data: CardData) -> void:
	if pile_type != PileType.DRAW:
		return

	_animate_draw_to_hand(card_data)


func _on_card_discarded(card_data: CardData, _reason: String) -> void:
	if pile_type != PileType.DISCARD:
		return

	if card_data == null:
		return

	_discard_queue.append(card_data)
	_process_discard_queue()


## 弃牌堆里的牌被变牌后，刷新对应卡面
func _on_card_transformed(card, _transform) -> void:
	if pile_type != PileType.DISCARD or card == null:
		return
	for child in card_stack.get_children():
		var ui := child as CardUI
		if ui != null and ui.card_data == card:
			ui.card_data = card


func _process_discard_queue() -> void:
	if _is_processing_discard_queue:
		return

	_is_processing_discard_queue = true
	while not _discard_queue.is_empty():
		var card_data: CardData = _discard_queue.pop_front()
		await _animate_discard_to_pile(card_data)
		_append_discard_card(card_data)

	_is_processing_discard_queue = false


func _append_discard_card(card_data: CardData) -> void:
	var card_ui := CARD_UI_SCENE.instantiate() as CardUI
	card_stack.add_child(card_ui)
	card_ui.card_data = card_data
	card_ui.scale = Vector2.ONE
	card_ui.position = Vector2(card_stack.get_child_count() * 0.8, card_stack.get_child_count() * 0.5)

	# 超过最大显示数量时移除最旧的卡牌
	# 注意：必须用 remove_child（同步移除）而不是只 queue_free（延迟到帧末）
	# queue_free 不会立即减少 get_child_count，while 循环会死循环
	while card_stack.get_child_count() > max_visible_cards:
		var oldest = card_stack.get_child(0)
		card_stack.remove_child(oldest)  # 同步移除 → get_child_count 立即减1
		oldest.queue_free()              # 延迟释放内存（安全）

	_relayout_discard_stack()


func _relayout_discard_stack() -> void:
	var total := card_stack.get_child_count()
	for i in range(total):
		var card_ui := card_stack.get_child(i) as Control
		if card_ui == null:
			continue
		var depth := total - 1 - i
		card_ui.position = Vector2(depth * 0.8, depth * 0.5)


func _animate_draw_to_hand(card_data: CardData) -> void:
	if _hand_ui == null or card_data == null:
		return

	var floating_card := CARD_UI_SCENE.instantiate() as CardUI
	add_child(floating_card)
	floating_card.top_level = true
	floating_card.card_data = card_data
	floating_card.scale = Vector2.ONE


	var start_pos := pile_back.global_position + pile_back.size * 0.5 - CARD_VISUAL_SIZE * 0.5
	var target_pos := _hand_ui.global_position + _hand_ui.size * 0.5 - CARD_VISUAL_SIZE * 0.5
	floating_card.global_position = start_pos

	var tween := create_tween()
	tween.set_ease(Tween.EASE_OUT)
	tween.set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(floating_card, "global_position", target_pos, 0.32)
	await tween.finished
	floating_card.queue_free()


func _animate_discard_to_pile(card_data: CardData) -> void:
	if _hand_ui == null or card_data == null:
		return

	var floating_card := CARD_UI_SCENE.instantiate() as CardUI
	add_child(floating_card)
	floating_card.top_level = true
	floating_card.card_data = card_data
	floating_card.scale = Vector2.ONE


	var start_pos := _hand_ui.global_position + _hand_ui.size * 0.5 - CARD_VISUAL_SIZE * 0.5
	var target_pos := pile_back.global_position + pile_back.size * 0.5 - CARD_VISUAL_SIZE * 0.5
	floating_card.global_position = start_pos

	var tween := create_tween()
	tween.set_ease(Tween.EASE_IN_OUT)
	tween.set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(floating_card, "global_position", target_pos, 0.28)
	tween.parallel().tween_property(floating_card, "rotation", deg_to_rad(8.0), 0.14)
	tween.parallel().tween_property(floating_card, "rotation", 0.0, 0.14).set_delay(0.14)
	await tween.finished
	floating_card.queue_free()


func _update_count_label(count: int) -> void:
	count_label.text = str(count)
