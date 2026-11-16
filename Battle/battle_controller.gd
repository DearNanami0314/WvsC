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
const BATTLE_ENVIRONMENT_SCRIPT := preload("res://Core/Environment/battle_environment.gd")
const MERLIN_DATA := preload("res://Data/merlin.tres")
const DEFAULT_BATTLE_CONFIG := preload("res://Data/Battles/boss_tentacle.tres")

# 状态 ID → StatusData 资源映射（由 addons/csv_tres 自动生成注册表）
const _STATUS_REGISTRY := preload("res://Generated/status_registry.gd")
const BATTLE_LOG_SCRIPT := preload("res://Core/Log/battle_log.gd")
const CARD_TRANSFORM_SCRIPT := preload("res://Core/Cards/card_transform.gd")
const CARD_TRANSFORM_SERVICE := preload("res://Core/Cards/card_transform_service.gd")

# =========================================================
# 战斗总编排（多敌人版本，Demo 0.95）
# =========================================================

@onready var turn_manager: TurnManager = $TurnManager
@onready var player_controller: PlayerController = $PlayerController
@onready var enemy_container: Node2D = $BattlefieldLayer/EnemyContainer

var defeat_rule: DefeatRule
var battle_log: BattleLog = null
var is_battle_over := false
var _enemy_controllers: Array[EnemyController] = []

## 全体怪物共享的牌堆（52 张，Demo 1.4 怪物牌型机制）
var _monster_deck: MonsterDeck = null

## 角色运行时状态（跨战斗持久）
## Demo 0.95: 自动从 merlin.tres 创建
## Demo 1.0: 由 RunManager / 存档系统注入
var character_stats: CharacterStats = null

## 战斗天气 / 场地管理器
var battle_environment: BattleEnvironment = null

## 战斗配置（敌人/战场/规则/奖励）
## Demo 0.95: 自动从默认 .tres 加载
## Demo 1.0: 由关卡流程引擎注入
var battle_config: BattleConfig = null

const MANUAL_TEST_MODE := true

## 持有型(buff)效果的来源前缀（用于整体撤销，如销毁 buff 牌时）
const HOLD_SOURCE_PREFIX := "hold:"

## 持有型效果刷新是否已排队（合并同帧内的多次销毁）
var _hold_refresh_pending := false


func _ready() -> void:
	defeat_rule = DEFEAT_RULE_SCRIPT.new()
	add_child(defeat_rule)

	battle_log = BATTLE_LOG_SCRIPT.new()
	battle_log.name = "BattleLog"
	add_child(battle_log)

	Events.turn_ended.connect(_on_turn_ended)
	Events.player_turn_ended.connect(_on_player_turn_ended)
	Events.phase_advance_requested.connect(_on_phase_advance_requested)
	Events.draw_failed.connect(_on_draw_failed)
	Events.battle_over_screen_requested.connect(_on_battle_over_screen_requested)
	Events.card_transformed.connect(_on_card_transformed)
	Events.damage_dealt.connect(_on_damage_dealt)
	# 牌被销毁 → 刷新持有效果（buff 牌销毁即失效）
	Events.card_destroyed.connect(_on_card_destroyed)
	# 玩家回合开始 → 敌人抽牌并规划（提前展示行动计划）
	Events.turn_started.connect(_on_turn_started)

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
	if battle_log != null:
		battle_log.begin_battle()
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

	# 0b2. 天气 / 场地
	_init_battle_environment()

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
		# 记录战前销毁堆大小，供 sync_after_battle 计算战斗中新增销毁数
		character_stats._pre_battle_destroyed_count = battle_destroyed.size()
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
	# 创建全体共享的怪物牌堆（52 张）
	_monster_deck = MonsterDeck.new()
	_spawn_enemies(enemy_datas)

	# 4. 持有型JQK生效（可刷新：牌库变化/牌被销毁时会重算）
	refresh_hold_effects(true)

	# 5. 持续性战斗前置状态生效（跨战斗持久，如女祭司1 的闪避祝福）
	_apply_pre_battle_statuses()

	# 6. 开始玩家回合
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
			ctrl.setup(data, i, _monster_deck, player_controller)
			_enemy_controllers.append(ctrl)

	Log.d("[BattleController] 生成了 %d 个敌人" % enemy_datas.size())
	for i in range(_enemy_controllers.size()):
		var ec = _enemy_controllers[i]
		var lc = ec.get_parent().get_node_or_null("LifeComponent") if ec else null
		var hp = lc.current_hp if lc else "?"
		var mhp = lc.max_hp if lc else "?"
		Log.d("[BattleController] 敌人[%d]: %s HP=%s/%s" % [i, ec._data.enemy_name if ec and ec._data else "?", hp, mhp])


## 创建天气/场地管理器，并应用战斗配置的初始环境
func _init_battle_environment() -> void:
	battle_environment = BATTLE_ENVIRONMENT_SCRIPT.new()
	battle_environment.name = "BattleEnvironment"
	add_child(battle_environment)
	battle_environment.setup(self)

	if battle_config == null:
		return
	if battle_config.initial_weather != null:
		battle_environment.set_weather(
			battle_config.initial_weather.id, -2, "replace", "battle_config"
		)
	if battle_config.initial_field != null:
		battle_environment.set_field(
			battle_config.initial_field.id, -2, "replace", "battle_config"
		)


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


## 持有型牌生效：以"当前生效牌库 = 就绪 + 弃牌（不含销毁）"为准重算
## - 所有被动加成通过 hold_sequence 里的 passive_bonus 效果重算
## - 其它持有型：先移除所有来源为 hold: 的状态，再重新施加（带来源标记）
## is_battle_start = true 时，带 battle_start_only 参数的效果才会执行
## 战斗开始时调用一次；之后每张牌被销毁时再次调用 → 销毁 buff 牌即令其失效
func refresh_hold_effects(is_battle_start: bool = false) -> void:
	if character_stats == null or player_controller == null:
		return
	var dm = player_controller.deck_manager
	var stack: EffectStack = player_controller.get_effect_stack()
	if dm == null or stack == null:
		return

	# 1) 清空旧的持有效果
	var status_comp: StatusComponent = player_controller.get_node_or_null("StatusComponent")
	if status_comp != null:
		status_comp.remove_by_source_prefix(HOLD_SOURCE_PREFIX)
	character_stats.bonus_damage = 0
	character_stats.bonus_heal = 0
	character_stats.passive_discard_retain = 0

	# 2) 生效牌库 = 就绪 + 弃牌（销毁的牌不生效）
	var active_deck: Array = []
	active_deck.append_array(dm.draw_pile)
	active_deck.append_array(dm.discard_pile)

	# 3) 重新施加持有型效果
	# passive_bonus 必须先生效（同步执行），否则 heal/block 可能先于加成结算，
	# 导致结果依赖牌堆顺序。
	var pushed := 0
	for card in active_deck:
		if not (card is CardData):
			continue
		var cd: CardData = card
		if cd.special != null and cd.special.has_hold():
			var ctx := _hold_effect_context(cd, dm, stack, is_battle_start)
			for e in cd.special.hold_sequence.create_effects():
				if _is_passive_bonus(e):
					e.execute(ctx)
				else:
					stack.push(e, ctx)
					pushed += 1

	if character_stats.bonus_damage > 0:
		Log.d("[BattleController] 被动伤害加成: +%d" % character_stats.bonus_damage)
	if character_stats.bonus_heal > 0:
		Log.d("[BattleController] 被动治疗加成: +%d" % character_stats.bonus_heal)
	if character_stats.passive_discard_retain > 0:
		Log.d("[BattleController] 被动弃牌保留: +%d" % character_stats.passive_discard_retain)

	if pushed > 0:
		await stack.resolve_all()


func _is_passive_bonus(e) -> bool:
	if e == null:
		return false
	var script = e.get_script()
	if script == null:
		return false
	return str(script.resource_path).ends_with("passive_bonus_effect.gd")


func _hold_effect_context(cd: CardData, dm, stack: EffectStack, is_battle_start: bool) -> Dictionary:
	return {
		"player_controller": player_controller,
		"deck_manager": dm,
		"hand_manager": player_controller.hand_manager,
		"effect_stack": stack,
		"battle_controller": self,
		"source": "passive_hold",
		"source_node": player_controller,
		"targets": [player_controller],
		"character_stats": character_stats,
		# 战斗开始时施加的状态跳过下次衰减，否则会被立刻衰减
		# （refresh_hold_effects 在 _ready 阶段执行，turn_manager.start_player_turn 紧随其后）
		"caster_side": Phase.Side.PLAYER,
		"decay_delay": 1,
		# battle_start_only 效果用它判断是否允许执行
		"is_battle_start": is_battle_start,
		# 来源标记：便于整体撤销（销毁 buff 牌时 remove_by_source_prefix）
		"status_source_id": HOLD_SOURCE_PREFIX + cd.id,
	}


## 一张牌被销毁 → 延后刷新持有效果（避免在效果结算栈内重入）
func _on_card_destroyed(_card) -> void:
	if is_battle_over or _hold_refresh_pending:
		return
	_hold_refresh_pending = true
	call_deferred("_deferred_refresh_hold_effects")


## 一张牌发生变化：若它在生效牌库中，重算持有效果（可能变成/不再是持有型）
func _on_card_transformed(card, _transform) -> void:
	if is_battle_over or _hold_refresh_pending:
		return
	if player_controller == null or player_controller.deck_manager == null:
		return
	var dm = player_controller.deck_manager
	if dm.draw_pile.has(card) or dm.discard_pile.has(card):
		_hold_refresh_pending = true
		call_deferred("_deferred_refresh_hold_effects")


func _deferred_refresh_hold_effects() -> void:
	_hold_refresh_pending = false
	await refresh_hold_effects(false)


## 持续性战斗前置状态生效：每次战斗开始时施加 CharacterStats.pre_battle_statuses 中的状态
## 与 _apply_hold_effects 区别：hold 依赖牌库中的持有型牌，pre_battle_statuses 是跨战斗持久的剧情效果
func _apply_pre_battle_statuses() -> void:
	if character_stats == null or character_stats.pre_battle_statuses.is_empty():
		return
	var status_comp: StatusComponent = player_controller.get_node_or_null("StatusComponent")
	if status_comp == null:
		push_warning("[BattleController] _apply_pre_battle_statuses: 玩家无 StatusComponent")
		return
	for entry in character_stats.pre_battle_statuses:
		var sid: String = entry.get("status_id", "")
		var stacks: int = int(entry.get("stacks", 1))
		if sid.is_empty():
			continue
		var status_data: StatusData = _STATUS_REGISTRY.get_entry(sid)
		if status_data == null:
			push_warning("[BattleController] _apply_pre_battle_statuses: 未知状态 ID: %s" % sid)
			continue
		# decay_delay=1 跳过本次回合衰减（与 _apply_hold_effects 一致）
		status_comp.apply_status(status_data, stacks, player_controller, Phase.Side.PLAYER, 1)
		Log.d("[BattleController] 持续状态生效: %s ×%d" % [sid, stacks])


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


## 玩家回合开始 → 让所有存活敌人抽牌并规划（把行动计划提前展示给玩家）
func _on_turn_started(side) -> void:
	if side != Phase.Side.PLAYER:
		return
	if is_battle_over:
		return
	await _plan_enemy_turns()


## 逐个敌人抽牌 + 规划（按 action_order 串行）
func _plan_enemy_turns() -> void:
	var order: Array = battle_config.get_action_order() if battle_config != null else range(_enemy_controllers.size())
	for idx in order:
		if is_battle_over:
			return
		if idx < 0 or idx >= _enemy_controllers.size():
			continue
		var ctrl: EnemyController = _enemy_controllers[idx]
		if ctrl == null:
			continue
		await ctrl.plan_turn()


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

		# 战斗结束：清理战斗内变化（END_OF_BATTLE + UNTIL_DISCARD）
		var all_cards: Array = []
		all_cards.append_array(player_controller.deck_manager.draw_pile)
		all_cards.append_array(player_controller.deck_manager.discard_pile)
		all_cards.append_array(player_controller.deck_manager.destroyed_pile)
		CARD_TRANSFORM_SERVICE.expire_cards(
			all_cards, CARD_TRANSFORM_SCRIPT.Duration.END_OF_BATTLE, false
		)
		CARD_TRANSFORM_SERVICE.expire_cards(
			all_cards, CARD_TRANSFORM_SCRIPT.Duration.UNTIL_DISCARD, false
		)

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
func _on_damage_dealt(source: String, target: String, _amount: int, final_amount: int, _damage_type: String = DamageTypes.SLASH) -> void:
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
