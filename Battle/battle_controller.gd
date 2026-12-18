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
const REWARD_SCREEN_SCENE := preload("res://Scenes/Battle/reward_screen.tscn")
const REWARD_SERVICE := preload("res://Core/Rewards/reward_service.gd")
const CHARACTER_STATS_SCRIPT := preload("res://Core/Character/character_stats.gd")
const BATTLE_ENVIRONMENT_SCRIPT := preload("res://Core/Environment/battle_environment.gd")
const MERLIN_DATA := preload("res://Data/merlin.tres")
const DEFAULT_BATTLE_CONFIG := preload("res://Data/Battles/boss_tentacle.tres")

# 状态 ID → StatusData 资源映射（由 addons/csv_tres 自动生成注册表）
const _STATUS_REGISTRY := preload("res://Generated/status_registry.gd")
const BATTLE_LOG_SCRIPT := preload("res://Core/Log/battle_log.gd")
const CARD_TRANSFORM_SCRIPT := preload("res://Core/Cards/card_transform.gd")
const CARD_TRANSFORM_SERVICE := preload("res://Core/Cards/card_transform_service.gd")
const CARD_STATUS_SERVICE := preload("res://Core/Cards/card_status_service.gd")
const TIME_AXIS_SCRIPT := preload("res://Core/Combat/time_axis.gd")
const COMPANION_CONTROLLER_SCRIPT := preload("res://Battle/companion_controller.gd")
const ENEMY_REGISTRY := preload("res://Generated/enemy_registry.gd")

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
var _extra_action_queue: Array[EnemyController] = []
## 本场战斗统计（由 Events.damage_dealt 累计）
var _battle_damage_dealt: int = 0
var _battle_damage_taken: int = 0


## 角色运行时状态（跨战斗持久）
## Demo 0.95: 自动从 merlin.tres 创建
## Demo 1.0: 由 RunManager / 存档系统注入
var character_stats: CharacterStats = null

## 战斗天气 / 场地管理器
var battle_environment: BattleEnvironment = null

## 共享时间轴（混沌因子 token）
var time_axis: TimeAxis = null

## 随从控制器（回合末执行当前随从效果）
var companion_controller: Node = null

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
	# 牌被销毁 → 刷新持有效果（buff 牌销毁即失效）
	Events.card_destroyed.connect(_on_card_destroyed)
	# 玩家回合开始 → 敌人抽牌并规划（提前展示行动计划）
	Events.turn_started.connect(_on_turn_started)
	# 战斗统计
	Events.damage_dealt.connect(_on_damage_dealt_stat)

	# 注册指令上下文（LogManager 控制台指令通过 BattleController 执行）
	Log.register_command_context(self)

	# 随从控制器：必须在战斗开始前就位，才能接住第一个玩家回合结束
	companion_controller = COMPANION_CONTROLLER_SCRIPT.new()
	companion_controller.name = "CompanionController"
	add_child(companion_controller)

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


func _on_damage_dealt_stat(_source: String, target: String, _amount: int, final_amount: int, _damage_type: String) -> void:
	if final_amount <= 0:
		return
	if player_controller != null and target == String(player_controller.name):
		_battle_damage_taken += final_amount
	else:
		_battle_damage_dealt += final_amount


func start_battle() -> void:
	_battle_damage_dealt = 0
	_battle_damage_taken = 0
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
		RunManager.shuffle_array(character_stats.draw_pile)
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
	# 2.1 随从：绑定控制器 + 刷新角色旁立绘
	if companion_controller != null:
		companion_controller.setup(player_controller, self)
	var companion_view := get_node_or_null("BattlefieldLayer/PlayerCharacter/CompanionView")
	if companion_view != null and companion_view.has_method("setup"):
		companion_view.setup(character_stats)

	# 3. 初始化敌人（从 battle_config 读取）
	var enemy_datas: Array[EnemyData] = battle_config.enemies
	if defeat_rule and defeat_rule.has_method("set_enemy_count"):
		defeat_rule.set_enemy_count(enemy_datas.size())
	# 共享时间轴（混沌因子 token）
	time_axis = TIME_AXIS_SCRIPT.new()
	_spawn_enemies(enemy_datas)

	# 4. 持有型JQK生效（可刷新：牌库变化/牌被销毁时会重算）
	refresh_hold_effects(true)

	# 5. 持续性战斗前置状态生效（跨战斗持久，如女祭司1 的闪避祝福）
	_apply_pre_battle_statuses()
	# 5.1 持续场数 BUFF 的开场状态
	_apply_active_buffs()

	# 5.5 怪物词条：战斗开始效果（弱点/抗力/免疫）+ 突袭
	await _apply_enemy_traits_battle_start()
	await _run_ambush_actions()

	# 6. 开始玩家回合
	turn_manager.start_player_turn()


## 批量生成敌人实例
func _spawn_enemies(enemy_datas: Array[EnemyData]) -> void:
	if enemy_datas.size() > BattleConfig.MAX_ENEMIES:
		push_warning("[BattleController] 敌人配置数量 %d 超过全局上限 %d，超出部分跳过" % [
			enemy_datas.size(), BattleConfig.MAX_ENEMIES
		])
	for i in range(mini(enemy_datas.size(), BattleConfig.MAX_ENEMIES)):
		var data: EnemyData = enemy_datas[i]
		if battle_config != null and battle_config.has_method("get_enemy_data_for_index"):
			var specialized := battle_config.get_enemy_data_for_index(i)
			if specialized != null:
				data = specialized
		if data == null:
			push_warning("[BattleController] _spawn_enemies: index=%d 的 enemy_data 为空，跳过" % i)
			continue
		_spawn_enemy_instance(data, i)

	Log.d("[BattleController] 生成了 %d 个敌人" % enemy_datas.size())
	for i in range(_enemy_controllers.size()):
		var ec = _enemy_controllers[i]
		var lc = ec.get_parent().get_node_or_null("LifeComponent") if ec else null
		var hp = lc.current_hp if lc else "?"
		var mhp = lc.max_hp if lc else "?"
		Log.d("[BattleController] 敌人[%d]: %s HP=%s/%s" % [i, ec._data.enemy_name if ec and ec._data else "?", hp, mhp])


## 计算新敌人的站位：已存活敌人占用的位置不重复使用
func _get_enemy_spawn_position(index: int) -> Vector2:
	if battle_config == null:
		return Vector2.ZERO
	var occupied: Array = []
	for ctrl in _enemy_controllers:
		if ctrl == null:
			continue
		var node := ctrl.get_parent() as Node2D
		if node == null:
			continue
		var life = node.get_node_or_null("LifeComponent")
		if life != null and life.is_dead():
			continue
		occupied.append(node.position)
	return battle_config.get_enemy_position(index, occupied)


## 生成单个敌人实例（战斗初始化与动态召唤共用）
func _spawn_enemy_instance(data: EnemyData, index: int, extra_traits: Array = []) -> EnemyController:
	if not extra_traits.is_empty():
		var copy: EnemyData = data.duplicate()
		copy.traits = data.traits.duplicate(true)
		for t in extra_traits:
			copy.traits.append(t)
		data = copy
	var enemy_node := ENEMY_SCENE.instantiate()
	enemy_node.name = "Enemy_%d" % index
	# 位置从 battle_config 获取；动态召唤自动填充 5 个位置中的空位
	enemy_node.position = _get_enemy_spawn_position(index)
	enemy_container.add_child(enemy_node)

	# 注入组件
	var el := ENEMY_LIFE_SCRIPT.new()
	el.name = "LifeComponent"
	el.max_hp = data.max_hp
	el.enemy_index = index
	enemy_node.add_child(el)

	var eb := BLOCK_COMPONENT_SCRIPT.new()
	eb.name = "BlockComponent"
	enemy_node.add_child(eb)

	var stack: EffectStack = player_controller.get_effect_stack()
	var esc := STATUS_COMPONENT_SCRIPT.new()
	esc.name = "StatusComponent"
	enemy_node.add_child(esc)
	esc.setup(stack, player_controller, player_controller.deck_manager, Phase.Side.ENEMY)

	# 每个敌人使用独立牌堆；词条可指定牌堆模式（如「连结」= 偶数牌堆）
	var deck_mode := EnemyTraitComponent.get_deck_mode_for(data)
	var monster_deck := MonsterDeck.new(deck_mode)
	var ctrl: EnemyController = enemy_node.get_node("EnemyController")
	if ctrl:
		ctrl.setup(data, index, monster_deck, player_controller, self)
		_enemy_controllers.append(ctrl)
		# 词条组件（EnemyTraitComponent 在 enemy.tscn 中）
		var trait_comp = enemy_node.get_node_or_null("EnemyTraitComponent")
		if trait_comp != null:
			trait_comp.setup(data, ctrl, player_controller, index)
			var trait_bar = enemy_node.get_node_or_null("EnemyTraitBar")
			if trait_bar != null:
				trait_bar.setup(trait_comp, index)
			# 混沌因子：注册共享时间轴 token
			var axis_cfg: Dictionary = trait_comp.get_time_axis_config()
			if not axis_cfg.is_empty():
				var axis_start := int(axis_cfg.get("start", -1))
				var axis_skill := str(axis_cfg.get("skill_id", ""))
				if axis_start > 0 and not axis_skill.is_empty() and time_axis != null:
					time_axis.register(ctrl, axis_start, axis_skill)
		# 按 EnemyData 换立绘；换图后重排头顶牌条/词条
		var enemy_ui = enemy_node.get_node_or_null("EnemyUI")
		if enemy_ui != null and enemy_ui.has_method("apply_enemy_data"):
			enemy_ui.apply_enemy_data(data)
		for bar_name in ["EnemyCardBar", "EnemyTraitBar"]:
			var bar = enemy_node.get_node_or_null(bar_name)
			if bar != null and bar.has_method("refresh_position"):
				bar.refresh_position()
	return ctrl


## 5 个固定站位是否还有空位（供「若有位置」类召唤检查）
func has_free_enemy_slot() -> bool:
	var alive := 0
	for ctrl in _enemy_controllers:
		if ctrl == null:
			continue
		var life = ctrl.get_parent().get_node_or_null("LifeComponent")
		if life == null or not life.is_dead():
			alive += 1
	return alive < BattleConfig.MAX_ENEMIES


## 让敌人原地进化为另一个敌人，保留原索引与站位
func evolve_enemy(ctrl, new_enemy_id: String) -> bool:
	if ctrl == null or not is_instance_valid(ctrl) or not ctrl.has_method("apply_evolution"):
		return false
	var data = ENEMY_REGISTRY.get_entry(new_enemy_id)
	if not (data is EnemyData):
		push_warning("[BattleController] evolve_enemy: 未知敌人 %s" % new_enemy_id)
		return false
	ctrl.apply_evolution(data)
	Events.append_battle_log("进化：%s -> %s" % [ctrl.get_parent().name, data.enemy_name], "TURN")
	Log.d("[BattleController] 敌人进化: %s" % data.enemy_name)
	return true


## 战斗中动态召唤敌人（计入全灭判定）
## summoner 非空且带「连结」词条时，召唤物获得「伴生」并以 summoner 为领导者
func spawn_enemy_by_id(enemy_id: String, summoner = null) -> EnemyController:
	var data = ENEMY_REGISTRY.get_entry(enemy_id)
	if not (data is EnemyData):
		push_warning("[BattleController] spawn_enemy_by_id: 未知敌人 %s" % enemy_id)
		return null
	if not has_free_enemy_slot():
		Log.d("[BattleController] 场上存活敌人已达上限 %d，跳过召唤 %s" % [BattleConfig.MAX_ENEMIES, enemy_id])
		Events.append_battle_log("场上已满（最多 %d 个敌人），%s 无法出现。" % [BattleConfig.MAX_ENEMIES, enemy_id], "TURN")
		return null
	var extra_traits: Array = []
	if summoner != null and is_instance_valid(summoner):
		var summoner_node: Node = summoner.get_parent() if summoner is Node and summoner.get_parent() != null else summoner
		var summoner_traits = summoner_node.get_node_or_null("EnemyTraitComponent")
		if summoner_traits == null and summoner is Node:
			summoner_traits = (summoner as Node).get_node_or_null("EnemyTraitComponent")
		if summoner_traits != null and summoner_traits.has_trait("link"):
			var leader_index: int = int(summoner.get_enemy_index()) if summoner.has_method("get_enemy_index") else int(summoner.get("_enemy_index"))
			extra_traits.append({"id": "symbiosis", "leader": leader_index})
	var index := _enemy_controllers.size()
	var ctrl := _spawn_enemy_instance(data, index, extra_traits)
	if ctrl == null:
		return null
	if defeat_rule != null and defeat_rule.has_method("add_enemy"):
		defeat_rule.add_enemy()
	var trait_comp = ctrl.get_parent().get_node_or_null("EnemyTraitComponent")
	if trait_comp != null:
		trait_comp.on_battle_start()
	Log.d("[BattleController] 动态召唤: %s (index=%d)" % [data.enemy_name, index])
	return ctrl


## 排队让敌人（通常为被牵绳的线结螨）在敌方回合末尾额外行动一次
func queue_extra_enemy_action(ctrl: EnemyController) -> void:
	if ctrl != null:
		_extra_action_queue.append(ctrl)


## 实际行动顺序 = 配置顺序 + 中途召唤追加的敌人
func _get_enemy_action_order() -> Array:
	var order: Array = []
	if battle_config != null:
		order = battle_config.get_action_order()
	else:
		for i in range(_enemy_controllers.size()):
			order.append(i)
	for i in range(_enemy_controllers.size()):
		if not order.has(i):
			order.append(i)
	return order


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


## 持续场数 BUFF：每场战斗开始时施加其 pre_battle_statuses
func _apply_active_buffs() -> void:
	if character_stats == null or character_stats.active_buffs.is_empty():
		return
	var buff_registry = load("res://Generated/battle_buff_registry.gd") if ResourceLoader.exists("res://Generated/battle_buff_registry.gd") else null
	if buff_registry == null:
		return
	var status_comp = player_controller.get_node_or_null("StatusComponent")
	if status_comp == null:
		return
	for entry in character_stats.active_buffs:
		var buff = buff_registry.get_entry(str(entry.get("id", "")))
		if buff == null:
			continue
		for s in buff.pre_battle_statuses:
			if not (s is Dictionary):
				continue
			var sid := str(s.get("status_id", ""))
			var stacks := int(s.get("stacks", 1))
			var status_data = _STATUS_REGISTRY.get_entry(sid)
			if status_data == null:
				push_warning("[BattleController] BUFF 状态不存在: %s" % sid)
				continue
			# decay_delay=1：跳过本回合衰减
			status_comp.apply_status(status_data, stacks, player_controller, Phase.Side.PLAYER, 1)
			Log.d("[BattleController] BUFF 开场状态: %s ×%d" % [sid, stacks])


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
		Log.d("[BattleController] 玩家回合结束 → 随从行动")
		# 随从先于敌方行动结算；若随从击杀最后一名敌人则直接结束
		if companion_controller != null:
			await companion_controller.trigger_player_turn_end()
			if is_battle_over:
				return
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
	var order: Array = _get_enemy_action_order()
	for idx in order:
		if is_battle_over:
			return
		if idx < 0 or idx >= _enemy_controllers.size():
			continue
		var ctrl: EnemyController = _enemy_controllers[idx]
		if ctrl == null:
			continue
		await ctrl.plan_turn()


## 战斗开始时结算所有敌人的词条 BATTLE_START（弱点/抗力/免疫等）
func _apply_enemy_traits_battle_start() -> void:
	for ctrl in _enemy_controllers:
		if ctrl == null:
			continue
		var trait_comp = ctrl.get_parent().get_node_or_null("EnemyTraitComponent")
		if trait_comp != null:
			await trait_comp.on_battle_start()


## 突袭：拥有 ambush 词条的敌人在玩家第 1 回合前完成一次「摸牌 + 行动」
func _run_ambush_actions() -> void:
	var order: Array = _get_enemy_action_order()
	for idx in order:
		if is_battle_over:
			return
		if idx < 0 or idx >= _enemy_controllers.size():
			continue
		var ctrl: EnemyController = _enemy_controllers[idx]
		if ctrl == null:
			continue
		var life := ctrl.get_parent().get_node_or_null("LifeComponent") as LifeComponent
		if life and life.is_dead():
			continue
		var trait_comp = ctrl.get_parent().get_node_or_null("EnemyTraitComponent")
		if trait_comp == null or not trait_comp.wants_ambush():
			continue
		Log.d("[BattleController] 突袭: %s 先行动一次" % ctrl._data.enemy_name)
		Events.append_battle_log("%s 突袭！先行动一次" % ctrl._data.enemy_name, "TURN")
		await ctrl.plan_turn()
		await ctrl.execute_action()


## 敌方回合行动序列（逐个执行敌人行动，按 BattleConfig.action_order 顺序）
func _start_enemy_turn_sequence() -> void:
	# 等待一帧确保 turn_started 信号处理完毕（时间条推进等）
	await get_tree().process_frame

	var order: Array = _get_enemy_action_order()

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
		await _drain_extra_actions()

	if is_battle_over:
		return

	Log.d("[BattleController] 敌方回合结束 → 进入下一个玩家回合")
	Events.append_battle_log("敌方回合结束，进入玩家回合", "TURN")
	# 敌方回合结束事件（强韧等词条在此同步结算）
	Events.turn_ended.emit(Phase.Side.ENEMY)

	# 一轮结束：所有时间轴 token -1；到点技能在效果栈为空时立即执行
	if time_axis != null:
		time_axis.advance_round_end()
		await flush_time_axis_triggers()
	if is_battle_over:
		return

	turn_manager.start_player_turn()


## 处理牵绳排队的额外行动：
## 威势中有牌 → 先行动，再抽一次牌；威势中无牌 → 先抽一次牌，再行动
func _drain_extra_actions() -> void:
	var extra_guard := 16
	while not _extra_action_queue.is_empty() and extra_guard > 0 and not is_battle_over:
		extra_guard -= 1
		var extra_ctrl: EnemyController = _extra_action_queue.pop_front()
		if extra_ctrl == null or not is_instance_valid(extra_ctrl):
			continue
		var extra_life := extra_ctrl.get_parent().get_node_or_null("LifeComponent") as LifeComponent
		if extra_life and extra_life.is_dead():
			continue
		Log.d("[BattleController] 额外行动: %s" % extra_ctrl._data.enemy_name)
		Events.append_battle_log("%s 再次行动！" % extra_ctrl._data.enemy_name, "TURN")
		if extra_ctrl.get_planned_hand_size() > 0:
			await extra_ctrl.execute_action()
			await extra_ctrl.plan_turn()
		else:
			await extra_ctrl.plan_turn()
			await extra_ctrl.execute_action()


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

	var pre_destroyed := character_stats._pre_battle_destroyed_count if character_stats != null else 0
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
		# 卡牌状态：战斗结束 / 直到弃牌堆（与变牌一致）
		CARD_STATUS_SERVICE.expire_cards(
			all_cards, CARD_TRANSFORM_SCRIPT.Duration.END_OF_BATTLE
		)
		CARD_STATUS_SERVICE.expire_cards(
			all_cards, CARD_TRANSFORM_SCRIPT.Duration.UNTIL_DISCARD
		)
		# 清掉卡牌状态提供的玩家状态
		var psc = player_controller.get_node_or_null("StatusComponent")
		if psc != null:
			psc.remove_by_source_prefix("cardstatus:")

		# 再同步到 CharacterStats
		character_stats.sync_after_battle(player_controller.deck_manager)
		Log.d("[BattleController] 牌堆状态已同步到 CharacterStats")

	var destroyed_in_battle := 0
	if player_controller and player_controller.deck_manager:
		destroyed_in_battle = maxi(player_controller.deck_manager.destroyed_pile.size() - pre_destroyed, 0)
	if character_stats != null:
		if _battle_damage_taken > 0:
			character_stats.add_stat("total_damage_taken", _battle_damage_taken)
		if _battle_damage_dealt > 0:
			character_stats.add_stat("total_damage_dealt", _battle_damage_dealt)
	var final_deck_size := 0
	if player_controller and player_controller.deck_manager:
		final_deck_size = (
			player_controller.deck_manager.draw_pile.size()
			+ player_controller.deck_manager.discard_pile.size()
			+ player_controller.deck_manager.destroyed_pile.size()
		)
	# 收集统计数据
	var stats := {
		"turns": turn_manager.turn_number,
		"total_damage_taken": _battle_damage_taken,
		"cards_destroyed": destroyed_in_battle,
		"final_deck_size": final_deck_size,
	}

	# 显示结算界面 — 用 call_deferred 推到帧末执行
	# 避免在 EffectStack.resolve_all 调用栈深处同步 add_child + show_result
	# 防止 Godot 在迭代中修改场景树导致状态混乱
	var is_win := text == "Victorious!"
	# 先消耗已有 BUFF 的持续场数（本场已结束）；新奖励 BUFF 之后才发放
	if is_win and character_stats != null:
		character_stats.tick_buffs_after_battle()
	call_deferred("_show_victory_screen", is_win, stats, text)


## 在帧末显示结算/奖励界面（_on_battle_over_screen_requested 通过 call_deferred 触发）
func _show_victory_screen(is_win: bool, stats: Dictionary, text: String) -> void:
	if is_win and RunManager.run_state != null:
		var node = RunManager.get_pending_battle_node()
		var tarot = RunManager.get_current_tarot_card()
		var enemies: Array = battle_config.enemies if battle_config != null else []
		var rng = RunManager.run_state.rng
		var bundle: Dictionary = REWARD_SERVICE.build_bundle(
			battle_config, node, tarot, enemies, rng
		)
		var rs := REWARD_SCREEN_SCENE.instantiate()
		add_child(rs)
		rs.show_bundle(bundle, stats, text)
		return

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


## 效果栈为空时执行已排队的时间轴技能
func flush_time_axis_triggers() -> void:
	if time_axis == null:
		return
	# 触发技能本身可能再次推进时间轴（例如带 adjust_time_bar 的效果），
	# 因此循环取队列，但加上限防止意外递归。
	var guard := 0
	while guard < 20:
		guard += 1
		var pending: Array = time_axis.take_pending()
		if pending.is_empty():
			return
		for ctrl in pending:
			if is_battle_over:
				return
			if ctrl == null:
				continue
			if ctrl.has_method("is_time_axis_dead") and ctrl.is_time_axis_dead():
				continue
			if ctrl.has_method("execute_time_axis_triggers"):
				await ctrl.execute_time_axis_triggers()


func get_time_axis():
	return time_axis
