class_name CardCheckPanel
extends CanvasLayer

# =========================================================
# 抽卡判定面板 (Demo 1.9-P5)
# 职责：展示随机取样的牌、判定摘要，玩家确认后进入成功/失败分支
# =========================================================

signal check_finished(success: bool)

const CARD_UI_SCENE := preload("res://Scenes/CardUI/card_ui.tscn")

@onready var panel: Panel = $Root/Panel
@onready var title_label: Label = $Root/Panel/VBox/Title
@onready var prompt_label: Label = $Root/Panel/VBox/Prompt
@onready var cards: HFlowContainer = $Root/Panel/VBox/CardsScroll/Cards
@onready var result_label: Label = $Root/Panel/VBox/Result
@onready var continue_button: Button = $Root/Panel/VBox/Continue

var _success: bool = false


func _ready() -> void:
	visible = false
	continue_button.pressed.connect(_on_continue)


func show_check(node, result: Dictionary) -> void:
	title_label.text = str(node.title) if not str(node.title).is_empty() else "判定"
	prompt_label.text = str(node.prompt)
	_clear_cards()
	for card in result.get("cards", []):
		var ui = CARD_UI_SCENE.instantiate()
		ui.custom_minimum_size = Vector2(115, 146)
		cards.add_child(ui)
		ui.card_data = card

	_success = bool(result.get("success", false))
	result_label.text = str(result.get("summary", ""))
	result_label.add_theme_color_override(
		"font_color",
		Color(0.55, 1.0, 0.6) if _success else Color(1.0, 0.5, 0.5)
	)
	visible = true
	continue_button.grab_focus()


func _on_continue() -> void:
	visible = false
	check_finished.emit(_success)


func _clear_cards() -> void:
	for child in cards.get_children():
		child.free()
