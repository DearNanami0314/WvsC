class_name DamageChoiceUI
extends CanvasLayer

# =========================================================
# 受伤三选一弹窗 (Demo 0.7)
# 职责：监听 Events.damage_choice_requested → 弹出面板 → 玩家点击
#       → 发射 Events.damage_choice_selected(choice)
# 选项1规则：整额单选，目标堆需 ≥amount 张才可选（不足则禁用按钮）
# =========================================================

@onready var _root: Control = $Root
@onready var _panel: Panel = $Root/Panel
@onready var _title: Label = $Root/Panel/VBox/Title
@onready var _btn_hand: Button = $Root/Panel/VBox/HandButton
@onready var _btn_draw: Button = $Root/Panel/VBox/DrawButton
@onready var _btn_discard: Button = $Root/Panel/VBox/DiscardButton


func _ready() -> void:
	_root.visible = false
	Events.damage_choice_requested.connect(_on_damage_choice_requested)
	_btn_hand.pressed.connect(func(): _select("hand"))
	_btn_draw.pressed.connect(func(): _select("draw"))
	_btn_discard.pressed.connect(func(): _select("discard"))


func _on_damage_choice_requested(amount: int, options: Dictionary) -> void:
	_title.text = "受到 %d 点伤害，选择承受方式：" % amount

	var hand_n: int = int(options.get("hand", 0))
	var draw_n: int = int(options.get("draw", 0))
	var discard_n: int = int(options.get("discard", 0))
	var hand_ok: bool = bool(options.get("hand_enabled", false))
	var draw_ok: bool = bool(options.get("draw_enabled", false))
	var discard_ok: bool = bool(options.get("discard_enabled", false))

	_btn_hand.text = "弃置手牌 (%d/%d)" % [amount, hand_n]
	_btn_hand.disabled = not hand_ok
	_btn_draw.text = "弃置就绪堆 (%d/%d)" % [amount, draw_n]
	_btn_draw.disabled = not draw_ok
	_btn_discard.text = "销毁弃牌堆 (%d/%d) 永久" % [amount, discard_n]
	_btn_discard.disabled = not discard_ok

	_root.visible = true
	# 聚焦第一个可用按钮
	if hand_ok:
		_btn_hand.grab_focus()
	elif draw_ok:
		_btn_draw.grab_focus()
	elif discard_ok:
		_btn_discard.grab_focus()


func _select(choice: String) -> void:
	_root.visible = false
	Events.damage_choice_selected.emit(choice)