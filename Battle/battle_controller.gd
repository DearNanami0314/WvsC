class_name BattleController
extends Node2D

const DEFEAT_RULE_SCRIPT := preload("res://Core/Rules/defeat_rule.gd")
const STATUS_COMPONENT_SCRIPT := preload("res://Core/Status/status_component.gd")
const PLAYER_LIFE_SCRIPT := preload("res://Core/Components/player_life_component.gd")
const ENEMY_LIFE_SCRIPT := preload("res://Core/Components/enemy_life_component.gd")
const BLOCK_COMPONENT_SCRIPT := preload("res://Core/Components/block_component.gd")
const HAND_CARD_COMPONENT_SCRIPT := preload("res://Core/Components/hand_card_component.gd")
const CHOICE_OVERLAY_SCENE := preload("res://Scenes/UI/choice_overlay.tscn")
const UI_CHOICE_PROVIDER_SCRIPT := preload("res://Core/Choice/providers/ui_choice_provider.gd")
const ENEMY_SCENE := preload("res://Battle/enemy.tscn")
const VICTORY_SCREEN_SCENE := preload("res://Scenes/Battle/victory_screen.tscn")
const CHARACTER_STATS_SCRIPT := preload("res://Core/Character/character_stats.gd")
const MERLIN_DATA := preload("res://Data/merlin.tres")
const DEFAULT_BATTLE_CONFIG := preload("res://Data/Battles/boss_tentacle.tres")

# =========================================================
# 战斗总编排（多敌人版本，Demo 0.95）
# =========================================================

@onready var turn_manager: TurnManager = $TurnManager
@onready var player_controller: PlayerController = $PlayerController
@onready var enemy_container: Node2D = $BattlefieldLayer/EnemyContainer

var defeat_rule: DefeatRule
var is_battle_over := false
var _enemy_controllers: Array[EnemyController] = []

## 角色运行时状态（跨战斗持久）
## Demo 0.95: 自动从 merlin.tres 创建
## Demo 1.0: 由 RunManager / 存档系统注入
var character_stats: CharacterStats = null

## 战斗配置（敌人/战场/规则/奖励）
## Demo 0.95: 自动从默认 .tres 加载
## Demo 1.0: 由关卡流程引擎注入
var battle_config: BattleConfig = null

const MANUAL_TEST_MODE := true


func _ready() -> void:
	defeat_rule = DEFEAT_RULE_SCRIPT.new()
	add_child(defeat_rule)

	Events.turn_ended.connect(_on_turn_ended)
	Events.player_turn_ended.connect(_on_player_turn_ended)
	Events.phase_advance_requested.connect(_on_phase_advance_requested)
	Events.draw_failed.connect(_on_draw_failed)
	Events.battle_over_screen_requested.connect(_on_battle_over_screen_requested)
	Events.damage_dealt.connect(_on_damage_dealt)

	# 注册指令上下文（LogManager 控制台指令通过 BattleController 执行）
	Log.register_command_context(self)

	_init_choice_service()
	start_battle()


func _init_choice_service() -> void:
	var overlay := CHOICE_OVERLAY_SCENE.instantiate()
	add_child(overlay)
	var provider = UI_CHOICE_PROVIDER_SCRIPT.new()
	provider.name = "UIChoiceProvider"
	add_child(provider)

	var hand_ui: Node = null
	var player_hud := get_node_or_null("PlayerHUD")
	if player_hud and player_hud.has_method("get_hand_ui"):
		hand_ui = player_hud.get_hand_ui()

	provider.setup(overlay, hand_ui)
	ChoiceService.install_provider(provider)


func start_battle() -> void:
	Log.d("[BattleController] ====== 战斗开始 ======")
	Events.append_battle_log("====== 战斗开始 ======", "RESULT")

	# 0a. 加载战斗配置
	if battle_config == null:
		# 优先从 RunManager 获取（探索流程注入）
		var rm_config: BattleConfig = null
		if RunManager.run_state != null:
			rm_config = RunManager.get_pending_battle_config()
		battle_config = rm_config if rm_config != null else DEFAULT_BATTLE_CONFIG
	Log.d("[BattleController] 战斗配置: %s (type=%d, 敌人=%d)" % [
		battle_config.battle_id, battle_config.battle_type, battle_config.get_enemy_count()
	])

	# 0b. 初始化角色状态
	if character_stats == null:
		# 优先使用 RunManager 的跨战斗持久状态
		if RunManager.run_state != null and RunManager.character_stats != null:
			character_stats = RunManager.character_stats
			Log.d("[BattleController] 使用 RunManager 注入的 CharacterStats")
		else:
			character_stats = CHARACTER_STATS_SCRIPT.new()
			character_stats.init_from_data(MERLIN_DATA)
			Log.d("[BattleController] 独立模式：新建 CharacterStats")
	player_controller.set_character_stats(character_stats)

	# 0c. 初始化大小王面板
	var player_hud := get_node_or_null("PlayerHUD")
	if player_hud and player_hud.has_method("setup_jokers"):
		player_hud.setup_jokers(character_stats.big_joker, character_stats.little_joker)

	# 1. 构建牌组（draw_pile + discard_pile + destroyed_pile 都跨战斗持久）
	var battle_deck: Array
	var battle_discard: Array = []
	var battle_destroyed: Array = []
	if character_stats and not character_stats.draw_pile.is_empty():
		character_stats.draw_pile.shuffle()
		battle_deck = character_stats.draw_pile.duplicate()
		battle_discard = character_stats.discard_pile.duplicate()
		battle_destroyed = character_stats.destroyed_pile.duplicate()
		Log.d("[BattleController] 战斗开始: 就绪=%d, 弃牌=%d, 销毁=%d（从 character_stats 加载）" % [
			battle_deck.size(), battle_discard.size(), battle_destroyed.size()
		])
	else:
		battle_deck = DeckFactory.build_starting_deck()
	player_controller.init_deck(battle_deck, battle_discard, battle_destroyed)

	# 2. 初始化玩家组件
	_init_player_components()

	# 3. 初始化敌人（从 battle_config 读取）
	var enemy_datas: Array[EnemyData] = battle_config.enemies
	if defeat_rule and defeat_rule.has_method("set_enemy_count"):
		defeat_rule.set_enemy_count(enemy_datas.size())
	_spawn_enemies(enemy_datas)

	# 4. 持有型JQK生效
	_apply_hold_effects(battle_deck)

	# 5. 开始玩家回合
	turn_manager.start_player_turn()


## 批量生成敌人实例
func _spawn_enemies(enemy_datas: Array[EnemyData]) -> void:
	for i in range(enemy_datas.size()):
		var data: EnemyData = enemy_datas[i]
		if data == null:
			push_warning("[BattleController] _spawn_enemies: index=%d 的 enemy_data 为空，跳过" % i)
			continue

		var enemy_node := ENEMY_SCENE.instantiate()
		enemy_node.name = "Enemy_%d" % i
		# 位置从 battle_config 获取
		enemy_node.position = battle_config.get_enemy_position(i)
		enemy_container.add_child(enemy_node)

		# 注入组件
		var el := ENEMY_LIFE_SCRIPT.new()
		el.name = "LifeComponent"
		el.max_hp = data.max_hp
		el.enemy_index = i
		enemy_node.add_child(el)

		var eb := BLOCK_COMPONENT_SCRIPT.new()
		eb.name = "BlockComponent"
		enemy_node.add_child(eb)

		var stack: EffectStack = player_controller.get_effect_stack()
		var esc := STATUS_COMPONENT_SCRIPT.new()
		esc.name = "StatusComponent"
		enemy_node.add_child(esc)
		esc.setup(stack, player_controller, player_controller.deck_manager, Phase.Side.ENEMY)

		# 设置 EnemyController（含时间条初始化）
		var ctrl: EnemyController = enemy_node.get_node("EnemyController")
		if ctrl:
			ctrl.setup(data, i)
			_enemy_controllers.append(ctrl)

	Log.d("[BattleController] 生成了 %d 个敌人" % enemy_datas.size())
	for i in range(_enemy_controllers.size()):
		var ec = _enemy_controllers[i]
		var lc = ec.get_parent().get_node_or_null("LifeComponent") if ec else null
		var hp = lc.current_hp if lc else "?"
		var mhp = lc.max_hp if lc else "?"
		Log.d("[BattleController] 敌人[%d]: %s HP=%s/%s" % [i, ec._data.enemy_name if ec and ec._data else "?", hp, mhp])


func _init_player_components() -> void:
	BattleAPI.register_player_controller(player_controller)
	BattleAPI.register_deck_manager(player_controller.deck_manager)

	var stack := player_controller.get_effect_stack()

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

	var hc := HAND_CARD_COMPONENT_SCRIPT.new()
	hc.name = "HandCardComponent"
	player_controller.add_child(hc)
	hc.setup(player_controller.hand_manager, player_controller.deck_manager, stack)

	# 初始化玩家状态栏 UI
	var player_char := get_node_or_null("BattlefieldLayer/PlayerCharacter")
	if player_char:
		var status_bar := player_char.get_node_or_null("StatusBarUI")
		if status_bar and status_bar.has_method("setup"):
			status_bar.setup(player_controller)

	Log.d("[BattleController] 玩家组件初始化完成")


## 持有型牌生效：牌库中所有持有型牌的 hold 效果压入栈结算一次
func _apply_hold_effects(deck: Array) -> void:
	var stack: EffectStack = player_controller.get_effect_stack()
	if stack == null:
		return

	# 扫描牌库设置全局加成（♠J +bonus_damage, ♥J +bonus_heal）
	if character_stats:
		character_stats.bonus_damage = 0
		character_stats.bonus_heal = 0
		for card in deck:
			if not (card is CardData):
				continue
			var cd = card
			if cd.id == "spades_j":
				character_stats.bonus_damage += 1
			elif cd.id == "hearts_j":
				character_stats.bonus_heal += 1
		if character_stats.bonus_damage > 0:
			Log.d("[BattleController] ♠J 持有效果: bonus_damage +%d" % character_stats.bonus_damage)
		if character_stats.bonus_heal > 0:
			Log.d("[BattleController] ♥J 持有效果: bonus_heal +%d" % character_stats.bonus_heal)

	var ctx := {
		"player_controller": player_controller,
		"deck_manager": player_controller.deck_manager,
		"hand_manager": player_controller.hand_manager,
		"effect_stack": stack,
		"source": "passive_hold",
		"source_node": player_controller,
		"targets": [player_controller],
		"character_stats": character_stats,
		# 战斗开始时施加的状态跳过下次衰减，否则会被立刻衰减
		# （_apply_hold_effects 在 _ready 阶段执行，turn_manager.start_player_turn 紧随其后）
		"caster_side": Phase.Side.PLAYER,
		"decay_delay": 1,
	}
	var pushed := 0
	for card in deck:
		var cd = card
		if not (cd is CardData) or cd.special == null or not cd.special.has_hold():
			continue
		var effects: Array = cd.special.hold_sequence.create_effects()
		for e in effects:
			stack.push(e, ctx)
			pushed += 1
	if pushed > 0:
		stack.resolve_all()


func get_enemy_controllers() -> Array[EnemyController]:
	return _enemy_controllers.duplicate()


# =========================================================
# 回合控制
# =========================================================

func _on_player_turn_ended() -> void:
	if is_battle_over:
		return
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
		defeat_rule.force_lose("draw_failed_failsafe")


func _on_turn_ended(side) -> void:
	if is_battle_over:
		return
	if side == Phase.Side.PLAYER:
		Log.d("[BattleController] 玩家回合结束 → 进入敌方回合")
		Events.append_battle_log("玩家回合结束，进入敌方回合", "TURN")
		turn_manager.start_enemy_turn()
		_start_enemy_turn_sequence()


## 敌方回合行动序列（逐个执行敌人行动，按 BattleConfig.action_order 顺序）
func _start_enemy_turn_sequence() -> void:
	# 等待一帧确保 turn_started 信号处理完毕（时间条推进等）
	await get_tree().process_frame

	var order: Array[int] = []
	if battle_config != null:
		order = battle_config.get_action_order()
	else:
		order = range(_enemy_controllers.size())

	for enemy_idx in order:
		if is_battle_over:
			return
		if enemy_idx < 0 or enemy_idx >= _enemy_controllers.size():
			continue
		var ctrl: EnemyController = _enemy_controllers[enemy_idx]
		if ctrl == null:
			continue
		# 跳过已死亡的敌人
		var life := ctrl.get_parent().get_node_or_null("LifeComponent") as LifeComponent
		if life and life.is_dead():
			continue
		await ctrl.execute_action()

	if is_battle_over:
		return

	Log.d("[BattleController] 敌方回合结束 → 进入下一个玩家回合")
	Events.append_battle_log("敌方回合结束，进入玩家回合", "TURN")
	turn_manager.start_player_turn()


func _on_battle_over_screen_requested(text: String, _type) -> void:
	if is_battle_over:
		return
	is_battle_over = true
	Log.d("========================================")
	Log.d("[BattleController] !!! 战斗结束: %s" % text)
	Log.d("[BattleController] !!! is_battle_over=True, 敌人数=%d, 死亡数=%d" % [
		defeat_rule._total_enemy_count if defeat_rule else -1,
		defeat_rule._dead_enemy_indices.size() if defeat_rule else -1
	])
	Log.d("========================================")
	Events.append_battle_log("战斗结束：%s" % text, "RESULT")

	# 同步牌堆状态到 CharacterStats（跨战斗持久）
	if character_stats and player_controller and player_controller.deck_manager:
		# 战斗结束：先把手牌移入弃牌堆（不触发动画/信号）
		var hand := player_controller.hand_manager.get_cards() if player_controller.hand_manager else []
		if not hand.is_empty():
			for card in hand:
				player_controller.deck_manager.discard_pile.append(card)
			player_controller.hand_manager.cards.clear()
			Log.d("[BattleController] 手牌 %d 张已移入弃牌堆" % hand.size())
		# 再同步到 CharacterStats
		character_stats.sync_after_battle(player_controller.deck_manager)
		Log.d("[BattleController] 牌堆状态已同步到 CharacterStats")

	# 收集统计数据
	var stats := {
		"turns": turn_manager.turn_number,
		"total_damage_taken": 0,
		"cards_destroyed": 0,
		"final_deck_size": player_controller.deck_manager.draw_pile.size() if player_controller.deck_manager else 0,
	}

	# 显示结算界面 — 用 call_deferred 推到帧末执行
	# 避免在 EffectStack.resolve_all 调用栈深处同步 add_child + show_result
	# 防止 Godot 在迭代中修改场景树导致状态混乱
	var is_win := text == "Victorious!"
	call_deferred("_show_victory_screen", is_win, stats, text)


## 在帧末显示结算界面（_on_battle_over_screen_requested 通过 call_deferred 触发）
func _show_victory_screen(is_win: bool, stats: Dictionary, text: String) -> void:
	var vc := VICTORY_SCREEN_SCENE.instantiate()
	add_child(vc)
	# add_child 触发 vc._ready 同步完成（@onready 已填充）
	vc.show_result(is_win, stats, text)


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


## 玩家伤害减少时间条（精英战机制）
## 每 10 点伤害推进 3 格时间条
func _on_damage_dealt(source: String, target: String, _amount: int, final_amount: int) -> void:
	if is_battle_over:
		return
	# 只处理对敌人的伤害
	if not target.begins_with("Enemy_"):
		return
	# 解析敌人索引
	var idx := _parse_enemy_index(target)
	if idx < 0 or idx >= _enemy_controllers.size():
		return
	var ctrl: EnemyController = _enemy_controllers[idx]
	if ctrl == null or not ctrl.time_bar_active:
		return
	# 每 10 点伤害推进 3 格
	var advance := ceili(float(final_amount) / 10.0 * 3.0)
	if advance > 0:
		ctrl.adjust_time_bar(advance)
		Log.d("[BattleController] 伤害 %d → 时间条推进 %d 格 (enemy=%d)" % [final_amount, advance, idx])


func _parse_enemy_index(target_name: String) -> int:
	# "Enemy_0" → 0
	var prefix := "Enemy_"
	if not target_name.begins_with(prefix):
		return -1
	var suffix := target_name.substr(prefix.length())
	return suffix.to_int() if suffix.is_valid_int() else -1
