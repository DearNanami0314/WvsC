class_name BattleController
extends Node2D

const DEFEAT_RULE_SCRIPT := preload("res://Core/Rules/defeat_rule.gd")
const BLOODLUST_CHARM_SCRIPT := preload("res://Battle/relics/bloodlust_charm.gd")
const STATUS_COMPONENT_SCRIPT := preload("res://Core/Status/status_component.gd")
const PLAYER_LIFE_SCRIPT := preload("res://Core/Components/player_life_component.gd")
const ENEMY_LIFE_SCRIPT := preload("res://Core/Components/enemy_life_component.gd")
const BLOCK_COMPONENT_SCRIPT := preload("res://Core/Components/block_component.gd")
const HAND_CARD_COMPONENT_SCRIPT := preload("res://Core/Components/hand_card_component.gd")
const CHOICE_OVERLAY_SCENE := preload("res://Scenes/UI/choice_overlay.tscn")
const UI_CHOICE_PROVIDER_SCRIPT := preload("res://Core/Choice/providers/ui_choice_provider.gd")
const ENEMY_DATA_SCRIPT := preload("res://Data/Enemies/villager.tres")

# =========================================================
# 战斗总编排（对标教程 battle.gd）
# =========================================================

@onready var turn_manager: TurnManager = $TurnManager
@onready var player_controller: PlayerController = $PlayerController

var defeat_rule: DefeatRule
var is_battle_over := false


func _ready() -> void:
	defeat_rule = DEFEAT_RULE_SCRIPT.new()
	add_child(defeat_rule)

	Events.turn_ended.connect(_on_turn_ended)
	Events.enemy_turn_ended.connect(_on_enemy_turn_ended)
	Events.player_turn_ended.connect(_on_player_turn_ended)
	Events.phase_advance_requested.connect(_on_phase_advance_requested)
	Events.draw_failed.connect(_on_draw_failed)
	Events.battle_over_screen_requested.connect(_on_battle_over_screen_requested)

	# Demo 0.7: 初始化通用选择服务（UI provider）
	_init_choice_service()

	# Demo 0.6: 初始化被动遗物
	_init_relics()

	start_battle()


## 创建 ChoiceOverlay 并装入 ChoiceService 的 UI provider
func _init_choice_service() -> void:
	var overlay := CHOICE_OVERLAY_SCENE.instantiate()
	add_child(overlay)
	var provider = UI_CHOICE_PROVIDER_SCRIPT.new()
	provider.name = "UIChoiceProvider"
	add_child(provider)

	# 取 HandUI 供"受伤弃手牌"走手牌区点选
	var hand_ui: Node = null
	var player_hud := get_node_or_null("PlayerHUD")
	if player_hud and player_hud.has_method("get_hand_ui"):
		hand_ui = player_hud.get_hand_ui()

	provider.setup(overlay, hand_ui)
	ChoiceService.install_provider(provider)
	print("[BattleController] ChoiceService UI provider 已装载 (hand_ui=%s)" % [hand_ui != null])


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

	# 钩子1（持有型JQK）：扫描牌库，压入持有型牌的 hold 效果（给玩家持续增益）
	_apply_hold_effects(test_deck)

	turn_manager.start_player_turn()


## 钩子1（持有型）：牌库中所有持有型牌的 hold 效果压入栈结算一次
func _apply_hold_effects(deck: Array) -> void:
	var stack: EffectStack = player_controller.get_effect_stack()
	if stack == null:
		return
	var ctx := {
		"player_controller": player_controller,
		"deck_manager": player_controller.deck_manager,
		"hand_manager": player_controller.hand_manager,
		"effect_stack": stack,
		"source": "passive_hold",
		"source_node": player_controller,
		"targets": [player_controller],
	}
	var pushed := 0
	for card in deck:
		var cd := card as CardData
		if cd == null or cd.special == null or not cd.special.has_hold():
			continue
		var effects: Array = cd.special.hold_sequence.create_effects()
		for e in effects:
			stack.push(e, ctx)
			pushed += 1
	if pushed > 0:
		stack.resolve_all()
		print("[BattleController] 持有型牌生效: 压入 %d 个 hold 效果" % pushed)


func _init_relics() -> void:
	# 注入依赖到 BattleAPI
	BattleAPI.register_player_controller(player_controller)
	BattleAPI.register_deck_manager(player_controller.deck_manager)

	var stack := player_controller.get_effect_stack()

	# 初始化玩家组件 (Life + Block + Status)
	var pl: PlayerLifeComponent = PLAYER_LIFE_SCRIPT.new()
	pl.name = "LifeComponent"
	player_controller.add_child(pl)
	pl.setup(player_controller.hand_manager, player_controller.deck_manager, stack)

	var pb := BLOCK_COMPONENT_SCRIPT.new()
	pb.name = "BlockComponent"
	player_controller.add_child(pb)

	var psc := STATUS_COMPONENT_SCRIPT.new()
	psc.name = "StatusComponent"
	player_controller.add_child(psc)
	psc.setup(stack, player_controller, player_controller.deck_manager, Phase.Side.PLAYER)

	# 手牌结算组件（受伤三选一编排）
	var hc := HAND_CARD_COMPONENT_SCRIPT.new()
	hc.name = "HandCardComponent"
	player_controller.add_child(hc)
	hc.setup(player_controller.hand_manager, player_controller.deck_manager, stack)

	# 初始化敌方组件 (Life + Block + Status)
	var enemy_data: EnemyData = ENEMY_DATA_SCRIPT
	var enemy = $BattlefieldLayer/Enemy
	if enemy:
		var el: EnemyLifeComponent = ENEMY_LIFE_SCRIPT.new()
		el.name = "LifeComponent"
		el.max_hp = enemy_data.max_hp
		enemy.add_child(el)

		var eb := BLOCK_COMPONENT_SCRIPT.new()
		eb.name = "BlockComponent"
		enemy.add_child(eb)

		var esc := STATUS_COMPONENT_SCRIPT.new()
		esc.name = "StatusComponent"
		enemy.add_child(esc)
		esc.setup(stack, player_controller, player_controller.deck_manager, Phase.Side.ENEMY)

	# 传递 EnemyData 给 EnemyController（位于 BattlefieldLayer/Enemy 下）
	var enemy_controller := get_node_or_null("BattlefieldLayer/Enemy/EnemyController")
	if enemy_controller and enemy_controller is EnemyController:
		(enemy_controller as EnemyController).setup(enemy_data)
	else:
		push_warning("[BattleController] 未找到 EnemyController，敌方回合将无法执行")

	# 初始化遗物
	var charm := BLOODLUST_CHARM_SCRIPT.new()
	add_child(charm)
	charm.setup(stack)

	print("[BattleController] 生命/护甲/状态组件 + 遗物 初始化完成")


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
