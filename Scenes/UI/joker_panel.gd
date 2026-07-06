class_name JokerPanel
extends Control

# =========================================================
# 大小王面板 (Demo 0.95)
# 职责：左下角显示大小王图标，点击使用
#   - 大王：预言之力（抽3张牌）
#   - 小王：阿瓦隆庇护（获得庇护状态）
#   - 使用后图标变灰，战斗结束重置
# =========================================================

signal joker_used(which: String)  # "big" / "little"

@onready var big_icon: Button = $BigJokerIcon
@onready var little_icon: Button = $LittleJokerIcon

var _big_joker: CardData = null
var _little_joker: CardData = null
var _big_used: bool = false
var _little_used: bool = false


func _ready() -> void:
	big_icon.pressed.connect(_on_big_pressed)
	little_icon.pressed.connect(_on_little_pressed)
	_update_display()


func setup(big: CardData, little: CardData) -> void:
	_big_joker = big
	_little_joker = little
	_big_used = false
	_little_used = false
	_update_display()


func reset_for_battle() -> void:
	_big_used = false
	_little_used = false
	_update_display()


func _on_big_pressed() -> void:
	if _big_used or _big_joker == null:
		return
	joker_used.emit("big")


func _on_little_pressed() -> void:
	if _little_used or _little_joker == null:
		return
	joker_used.emit("little")


func mark_used(which: String) -> void:
	if which == "big":
		_big_used = true
	elif which == "little":
		_little_used = true
	_update_display()


func _update_display() -> void:
	# 大王
	if _big_joker == null:
		big_icon.visible = false
	else:
		big_icon.visible = true
		big_icon.text = "大王"
		big_icon.disabled = _big_used
		if _big_used:
			big_icon.modulate = Color(0.4, 0.4, 0.4, 0.6)
		else:
			big_icon.modulate = Color(1, 1, 1, 1)

	# 小王
	if _little_joker == null:
		little_icon.visible = false
	else:
		little_icon.visible = true
		little_icon.text = "小王"
		little_icon.disabled = _little_used
		if _little_used:
			little_icon.modulate = Color(0.4, 0.4, 0.4, 0.6)
		else:
			little_icon.modulate = Color(1, 1, 1, 1)
