class_name BattleController
extends Node2D

const DAMAGE_RULE_SCRIPT := preload("res://Core/Rules/damage_rule.gd")
const DEFEAT_RULE_SCRIPT := preload("res://Core/Rules/defeat_rule.gd")

# =========================================================
# 战斗总编排（对标教程 battle.gd）
# =========================================================

@onready var turn_manager: TurnManager = $TurnManager
@onready var player_controller: PlayerController = $PlayerController

var defeat_rule: DefeatRule
var is_battle_over := false


func _ready() -> void:
	var damage_rule := DAMAGE_RULE_SCRIPT.new()
	add_child(damage_rule)
	defeat_rule = DEFEAT_RULE_SCRIPT.new()
	add_child(defeat_rule)

	var enemy = $BattlefieldLayer/Enemy
	if enemy:
		enemy.set_defeat_rule(defeat_rule)

	Events.turn_ended.connect(_on_turn_ended)
	Events.enemy_turn_ended.connect(_on_enemy_turn_ended)
	Events.player_turn_ended.connect(_on_player_turn_ended)
	Events.phase_advance_requested.connect(_on_phase_advance_requested)
	Events.draw_failed.connect(_on_draw_failed)
	Events.battle_over_screen_requested.connect(_on_battle_over_screen_requested)

	start_battle()


const MANUAL_TEST_MODE := true

func start_battle() -> void:
	print("[BattleController] ====== 战斗开始 ======")
	Events.append_battle_log("====== 战斗开始 ======")
	print("[BattleController] 手动测试说明：")
	print("  推荐使用UI按钮：打出选牌 / 结束出牌阶段 / 弃置选牌")
	print("  键盘保留：E=结束出牌阶段")

	var test_deck: Array = []
	for suit in CardData.Suit.values():
		for rank in range(1, 11):
			var card := CardData.new()
			card.suit = suit
			card.rank = rank
			card.id = "%d_%d" % [suit, rank]
			card.display_name = card.get_short_text()
			test_deck.append(card)
	player_controller.init_deck(test_deck)

	turn_manager.start_player_turn()


func _on_player_turn_ended() -> void:
	if is_battle_over:
		return
	print("[BattleController] 玩家请求结束出牌阶段")
	Events.append_battle_log("玩家请求结束出牌阶段")
	if turn_manager.current_side == Phase.Side.PLAYER and turn_manager.current_phase == Phase.PlayerPhase.PLAY:
		turn_manager.complete_current_phase()


func _on_phase_advance_requested() -> void:
	if is_battle_over:
		return
	if turn_manager.current_side == Phase.Side.PLAYER:
		turn_manager.complete_current_phase()


func _on_draw_failed() -> void:
	if is_battle_over:
		return
	if defeat_rule:
		Events.append_battle_log("抽牌失败兜底触发失败结算")
		defeat_rule.force_lose("draw_failed_failsafe")


func _on_turn_ended(side) -> void:
	if is_battle_over:
		return
	if side == Phase.Side.PLAYER:
		print("[BattleController] 玩家回合结束 → 进入敌方回合")
		Events.append_battle_log("玩家回合结束，进入敌方回合")
		turn_manager.start_enemy_turn()


func _on_enemy_turn_ended() -> void:
	if is_battle_over:
		return
	print("[BattleController] 敌方回合结束 → 进入下一个玩家回合")
	Events.append_battle_log("敌方回合结束，进入玩家回合")
	turn_manager.start_player_turn()


func _unhandled_input(event: InputEvent) -> void:
	if is_battle_over:
		return
	if not MANUAL_TEST_MODE:
		return
	if not event is InputEventKey:
		return
	if not event.pressed or event.echo:
		return
	if event.keycode == KEY_E:
		if turn_manager.current_side == Phase.Side.PLAYER and turn_manager.current_phase == Phase.PlayerPhase.PLAY:
			Events.phase_advance_requested.emit()
			return


func _on_battle_over_screen_requested(text: String, type) -> void:
	if is_battle_over:
		return
	is_battle_over = true
	print("[BattleController] 收到战斗结束事件: text=%s, type=%s" % [text, str(type)])
	Events.append_battle_log("战斗结束事件：%s" % text)
