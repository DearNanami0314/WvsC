class_name PlayerHUD
extends CanvasLayer

# =========================================================
# 玩家 HUD 层
# 职责：手牌、牌堆、提示、操作按钮、技能token
# =========================================================

@onready var hand_ui: HandUI = %HandUI
@onready var draw_pile_ui: PileUI = %DrawPileUI
@onready var discard_pile_ui: PileUI = %DiscardPileUI
@onready var skill_token_ui = %SkillTokenUI
@onready var play_cards_button: Button = %PlayCardsButton
@onready var end_play_phase_button: Button = %EndPlayPhaseButton
@onready var discard_selected_button: Button = %DiscardSelectedButton
@onready var confirm_selection_button: Button = %ConfirmSelectionButton
@onready var subtitle_label: Label = %SubtitleLabel
@onready var buff_bar = %BuffBar
@onready var joker_panel = $Root/JokerPanel

var current_phase: int = Phase.PlayerPhase.TURN_START
var subtitle_tween: Tween
var is_battle_over: bool = false

const PHASE_SUBTITLE_DURATION := 1.0
const PHASE_FLOAT_DISTANCE := 10.0


func _ready() -> void:
	draw_pile_ui.setup(hand_ui)
	discard_pile_ui.setup(hand_ui)
	buff_bar.refresh()

	play_cards_button.pressed.connect(_on_play_cards_button_pressed)
	end_play_phase_button.pressed.connect(_on_end_play_phase_button_pressed)
	discard_selected_button.pressed.connect(_on_discard_selected_button_pressed)
	confirm_selection_button.pressed.connect(_on_confirm_selection_button_pressed)

	Events.turn_started.connect(_on_turn_started)
	Events.phase_changed.connect(_on_phase_changed)
	Events.battle_over_screen_requested.connect(_on_battle_over_screen_requested)
	Events.hand_selection_started.connect(_on_hand_selection_started)
	Events.hand_selection_count_changed.connect(_on_hand_selection_count_changed)
	Events.hand_selection_ended.connect(_on_hand_selection_ended)
	Events.discard_limit_set.connect(_on_discard_limit_set)


# =========================================================
# 手牌交互式选择（受伤弃手牌等）
# =========================================================

func _on_confirm_selection_button_pressed() -> void:
	Events.hand_selection_confirm_pressed.emit()


func _on_hand_selection_started(prompt: String, min_count: int, _max_count: int) -> void:
	# 选择期间禁用常规按钮，显示确认按钮
	play_cards_button.disabled = true
	end_play_phase_button.disabled = true
	discard_selected_button.disabled = true
	confirm_selection_button.visible = true
	confirm_selection_button.disabled = (0 < min_count)  # 0张时若min>0则不可确认
	_show_subtitle(prompt, true)


func _on_hand_selection_count_changed(current: int, min_count: int, max_count: int) -> void:
	confirm_selection_button.disabled = current < min_count or current > max_count
	confirm_selection_button.text = "确认选择 (%d/%d)" % [current, max_count]


func _on_hand_selection_ended() -> void:
	confirm_selection_button.visible = false
	subtitle_label.visible = false
	_update_buttons_by_phase(current_phase)


func get_hand_ui() -> HandUI:
	return hand_ui


## 初始化大小王面板
func setup_jokers(big: CardData, little: CardData) -> void:
	if joker_panel:
		joker_panel.setup(big, little)


## 获取大小王面板
func get_joker_panel():
	return joker_panel


func _on_play_cards_button_pressed() -> void:
	# 原来的"打出"按钮改为"理牌"按钮
	Events.sort_hand_requested.emit()


func _on_end_play_phase_button_pressed() -> void:
	if current_phase == Phase.PlayerPhase.PLAY:
		Events.phase_advance_requested.emit()


func _on_discard_selected_button_pressed() -> void:
	hand_ui.request_discard_selected()


func _on_turn_started(side) -> void:
	if is_battle_over:
		return
	buff_bar.refresh()

	var is_player_turn: bool = side == Phase.Side.PLAYER
	if not is_player_turn:
		play_cards_button.disabled = true
		end_play_phase_button.disabled = true
		discard_selected_button.disabled = true
		skill_token_ui.set_interaction_enabled(false)
		_show_phase_subtitle("敌方回合")
		return

	_update_buttons_by_phase(current_phase)


func _on_phase_changed(phase) -> void:
	if is_battle_over:
		return

	current_phase = phase
	_update_buttons_by_phase(phase)
	# 弃牌阶段的提示由 _on_discard_limit_set 显示（含具体张数）
	# 其他阶段用字幕标题（自动淡出）
	if phase != Phase.PlayerPhase.DISCARD:
		_show_phase_subtitle(_phase_to_text(phase))


## 弃牌阶段：显示"需弃 N 张牌"持续提示
func _on_discard_limit_set(count: int) -> void:
	if current_phase != Phase.PlayerPhase.DISCARD:
		return
	if count > 0:
		_show_subtitle("弃牌阶段：需弃 %d 张牌" % count, true)
	else:
		# count=0 不需要弃牌，隐藏提示
		subtitle_label.visible = false


func _update_buttons_by_phase(phase: int) -> void:
	# 理牌按钮在出牌和弃牌阶段都可用
	play_cards_button.disabled = phase not in [Phase.PlayerPhase.PLAY, Phase.PlayerPhase.DISCARD]
	end_play_phase_button.disabled = phase != Phase.PlayerPhase.PLAY
	discard_selected_button.disabled = phase != Phase.PlayerPhase.DISCARD
	skill_token_ui.set_interaction_enabled(phase == Phase.PlayerPhase.PLAY)


func _on_battle_over_screen_requested(text: String, _type) -> void:
	is_battle_over = true
	_show_subtitle(text, true)


func _show_phase_subtitle(text: String) -> void:
	_show_subtitle(text, false)


func _show_subtitle(text: String, persistent: bool) -> void:
	if subtitle_tween:
		subtitle_tween.kill()

	subtitle_label.text = text
	subtitle_label.visible = true
	subtitle_label.modulate = Color(1, 1, 1, 1)

	if persistent:
		return

	subtitle_tween = create_tween()
	subtitle_tween.tween_property(subtitle_label, "modulate:a", 0.0, PHASE_SUBTITLE_DURATION)
	await subtitle_tween.finished

	if subtitle_label.text == text:
		subtitle_label.visible = false


func _phase_to_text(phase: int) -> String:
	match phase:
		Phase.PlayerPhase.TURN_START:
			return "回合开始"
		Phase.PlayerPhase.DRAW:
			return "抽牌阶段"
		Phase.PlayerPhase.PLAY:
			return "出牌阶段"
		Phase.PlayerPhase.DISCARD:
			return "弃牌阶段"
		Phase.PlayerPhase.TURN_END:
			return "回合结束"
		_:
			return "阶段切换"
