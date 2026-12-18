extends Node

# =========================================================
# 周目管理器 (Autoload: RunManager)
# 职责：周目生命周期管理——创建/加载/结束周目，场景切换调度
#   - 持有 RunState（流程进度）+ CharacterStats（角色状态），跨场景持久
#   - 探索场景 ↔ 战斗场景切换的中枢
#   - 战斗结束后同步 CharacterStats 并返回探索场景
#   - 周目结束后切回主菜单
#
# 信号流：
#   MainMenu → start_new_demo_run() / load_saved_run() → change_scene(exploration)
#   [探索中] BattleNode → start_battle() → change_scene(battle)
#   [战斗中] VictoryScreen → on_battle_resolved() → sync → change_scene(exploration)
#   [探索中] next_node_id 为空 → run_completed → end_run() → change_scene(main_menu)
# =========================================================

# -------------------------
# 常量
# -------------------------
const MAIN_MENU_SCENE := "res://Scenes/UI/main_menu.tscn"
const EXPLORATION_SCENE := "res://Scenes/Exploration/exploration.tscn"
const BATTLE_SCENE := "res://Battle/battle.tscn"
const CHARACTER_STATS_SCRIPT := preload("res://Core/Character/character_stats.gd")
const MERLIN_DATA := preload("res://Data/merlin.tres")
const GATE_OF_BOUNDARY_CAMPAIGN := preload("res://Data/Campaigns/gate_of_boundary.tres")
const TEST_BATTLE_CONFIG := preload("res://Data/Battles/boss_tentacle.tres")
const VILLAGER_BATTLE_CONFIG := preload("res://Data/Battles/villager_battle.tres")
const VILLAGER_DEEPONE_BATTLE_CONFIG := preload("res://Data/Battles/villager_deepone_battle.tres")
const ELITE_PRIEST_BATTLE_CONFIG := preload("res://Data/Battles/elite_priest_battle.tres")
const CARD_HEARTS_Q := preload("res://Data/Cards/hearts_q.tres")
const CARD_SPADES_K := preload("res://Data/Cards/spades_k.tres")
const CARD_CLUBS_J := preload("res://Data/Cards/clubs_j.tres")
const BG_HALL := preload("res://Art/Scene/hall.png")
const BG_VILLAGER := preload("res://Art/Scene/villager.png")
const BG_SIGN := preload("res://Art/Scene/sign.png")
const BG_CAMPFIRE := preload("res://Art/Scene/campfire.png")
const BG_NOTE := preload("res://Art/Scene/note.png")
## 共享隐藏塔罗牌（各关之外，独立事件；由效果按需插入，可重复使用）
const TAROT_HIDDEN_REGISTRY := preload("res://Generated/tarot_hidden_registry.gd")

# -------------------------
# 运行时状态
# -------------------------
## 周目流程状态（跨场景持久）
var run_state: RunState = null
## 角色运行时状态（跨场景持久）
var character_stats: CharacterStats = null
## 待执行的战斗节点（进入 battle.tscn 时由 BattleController 读取）
var _pending_battle_node: BattleNode = null
## 上一次战斗的结果（"Victorious!" / "Game Over"）
var _last_battle_result: String = ""


# =========================================================
# 周目生命周期
# =========================================================

## 开始新周目
func start_new_run(run_config: RunConfig) -> void:
	if run_config == null:
		push_error("[RunManager] start_new_run: run_config 为空")
		return
	_init_new_run(run_config)
	Log.d("[RunManager] ====== 新周目开始: %s ======" % run_config.display_name)
	_transition_to_exploration()


## 主菜单调用 — 启动新的周目（封装 _build_run_config_from_campaign + start_new_run）
## seed_text: 玩家输入的种子文本（空=随机；数字=固定种子；字母=哈希为种子）
func start_new_demo_run(campaign: CampaignData = null, seed_text: String = "") -> void:
	if campaign == null:
		campaign = GATE_OF_BOUNDARY_CAMPAIGN
	var config := _build_run_config_from_campaign(campaign)
	config.run_seed_text = seed_text.strip_edges()
	config.run_seed = RunSeed.parse(seed_text)
	if not config.run_seed_text.is_empty():
		Log.s("使用固定种子：%s (seed=%d)" % [config.run_seed_text, config.run_seed], "SYSTEM")
	_init_new_run(config)
	Log.s("新周目已启动：%s" % config.display_name, "SYSTEM")
	_transition_to_exploration()


func _init_new_run(config: RunConfig) -> void:
	character_stats = CHARACTER_STATS_SCRIPT.new()
	character_stats.init_from_data(config.character_data)
	# 覆盖初始金币（campaign.starting_gold）
	if config.starting_gold > 0:
		character_stats.gold = config.starting_gold
	if character_stats.loop_count == 0:
		character_stats.loop_count = 1
	run_state = RunState.new()
	run_state.init(config)


## 主菜单调用 — 从存档加载周目（返回是否成功）
func load_saved_run() -> bool:
	var save_mgr = _save_manager()
	if save_mgr == null or not save_mgr.has_save():
		Log.d("[RunManager] 没有存档可加载")
		return false

	var save_data: Dictionary = save_mgr.load_game()
	if save_data.is_empty():
		return false

	var campaigns = load("res://Generated/campaign_registry.gd")
	var run_id := str(save_data.get("run_config_id", ""))
	var campaign: CampaignData = campaigns.get_entry(run_id) if campaigns != null else null
	if campaign == null:
		if not run_id.is_empty():
			push_warning("[RunManager] 存档剧本 %s 不存在，回退默认剧本" % run_id)
		campaign = GATE_OF_BOUNDARY_CAMPAIGN
	var config := _build_run_config_from_campaign(campaign)
	if config == null:
		return false

	run_state = RunState.new()
	run_state.run_config = config
	run_state.load_from_save(save_data["run_state"])

	character_stats = CHARACTER_STATS_SCRIPT.new()
	character_stats.init_from_data(config.character_data)
	character_stats.load_from_save(save_data["character_stats"])

	Log.s("存档已加载：节点=%s" % run_state.current_node_id, "SYSTEM")
	Log.d("[RunManager] ====== 周目已加载: %s (当前节点=%s) ======" % [
		config.display_name, run_state.current_node_id
	])
	_transition_to_exploration()
	return true


## 当前周目统一的随机数发生器（无周目时回退到全局随机）
func get_run_rng() -> RandomNumberGenerator:
	if run_state != null and run_state.rng != null:
		return run_state.rng
	return null


## 使用周目 RNG 洗牌（无周目时回退全局）
func shuffle_array(arr: Array) -> void:
	var rng := get_run_rng()
	if rng == null:
		arr.shuffle()
		return
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


## 使用周目 RNG 取 [0, size) 随机下标（无周目时回退全局）
func rand_int(size: int) -> int:
	if size <= 0:
		return 0
	var rng := get_run_rng()
	if rng == null:
		return randi() % size
	return rng.randi_range(0, size - 1)


## 使用周目 RNG 取 [lo, hi] 随机整数（无周目时回退全局）
func rand_range_int(lo: int, hi: int) -> int:
	if hi <= lo:
		return lo
	var rng := get_run_rng()
	if rng == null:
		return randi_range(lo, hi)
	return rng.randi_range(lo, hi)


## 结束周目
func end_run() -> void:
	Log.d("[RunManager] ====== 周目结束 ======")
	# 周目结束删除存档（通关或死亡后不保留）
	var save_mgr = _save_manager()
	if save_mgr != null:
		save_mgr.delete_save()
	run_state = null
	character_stats = null
	_pending_battle_node = null
	_last_battle_result = ""
	# 切回主菜单
	_transition_to_main_menu()


## 切换回主菜单场景
func _transition_to_main_menu() -> void:
	call_deferred("_do_change_scene", MAIN_MENU_SCENE)


# =========================================================
# 依赖访问
# =========================================================

## 运行时动态获取 SaveManager 单例。
## ⚠ 刻意不写 `SaveManager.xxx` 静态引用：SaveManager 已静态引用 RunManager，
##   双向静态引用会形成脚本循环依赖（run_manager.gd ↔ save_manager.gd），
##   导致退出时 GDScript 清理阶段按地址顺序随机崩溃（access violation）。
func _save_manager():
	return get_node_or_null("/root/SaveManager")


# =========================================================
# 场景切换
# =========================================================

## 切换到探索场景
func _transition_to_exploration() -> void:
	call_deferred("_do_change_scene", EXPLORATION_SCENE)


## 实际执行场景切换（deferred 调用，避免在 _ready 阶段直接 call）
func _do_change_scene(scene_path: String) -> void:
	Log.d("[RunManager] >>>> _do_change_scene 开始: target=%s" % scene_path)
	Log.d("[RunManager] 当前场景: %s" % (str(get_tree().current_scene.name) if get_tree().current_scene else "null"))
	get_tree().change_scene_to_file(scene_path)
	Log.d("[RunManager] >>>> change_scene_to_file 已返回，新场景应已加载")


## 切换到战斗场景
func start_battle(node: BattleNode) -> void:
	_pending_battle_node = node
	Log.d("[RunManager] 进入战斗: %s (next=%s)" % [
		node.battle_config.battle_id if node.battle_config else "?",
		node.victory_next_node
	])
	# 进入战斗前自动存档（保存的是战斗开始时的状态）
	var save_mgr = _save_manager()
	if save_mgr != null:
		save_mgr.save_game()
	call_deferred("_do_change_scene", BATTLE_SCENE)


## 战斗结束回调（由 VictoryScreen / RewardScreen 调用）
## rewards_already_granted=true 时不再走旧的静默发奖，避免双发
func on_battle_resolved(result: String, rewards_already_granted: bool = false) -> void:
	Log.d("[RunManager] ====== on_battle_resolved 入口: result=%s ======" % result)
	_last_battle_result = result
	Log.d("[RunManager] _last_battle_result 已设置: %s" % _last_battle_result)
	Log.d("[RunManager] _pending_battle_node=%s" % str(_pending_battle_node))

	# 战斗统计：每场战斗记一次出手数；胜利再记胜场
	if character_stats != null:
		character_stats.add_stat("battles_fought", 1)
		if result == "Victorious!":
			character_stats.add_stat("battles_won", 1)

	# 发放奖励（仅胜利时；奖励界面已发放则跳过）
	if result == "Victorious!" and _pending_battle_node != null:
		if not rewards_already_granted:
			Log.d("[RunManager] 开始发放奖励（旧路径）...")
			_grant_battle_rewards(_pending_battle_node)
			Log.d("[RunManager] 奖励发放完成")
		else:
			Log.d("[RunManager] 奖励已由 RewardScreen 发放，跳过旧路径")
	else:
		Log.d("[RunManager] 跳过奖励发放（非胜利或无 _pending_battle_node）")

	# 返回探索场景
	# ExplorationManager._ready() 会读取 _last_battle_result 继续流程
	Log.d("[RunManager] 调用 _transition_to_exploration()...")
	_transition_to_exploration()
	Log.d("[RunManager] _transition_to_exploration 已返回（call_deferred 已排队 _do_change_scene）")


# =========================================================
# 战斗配置读取（BattleController 注入用）
# =========================================================

## 获取待执行的战斗配置（BattleController._ready() 调用）
func get_pending_battle_config() -> BattleConfig:
	if _pending_battle_node != null:
		return _pending_battle_node.battle_config
	return null

## 获取上一次战斗结果
func get_last_battle_result() -> String:
	return _last_battle_result

## 获取待执行的战斗节点
func get_pending_battle_node() -> BattleNode:
	return _pending_battle_node

## 清除待执行战斗节点（战斗结果处理完毕后调用）
func clear_pending_battle() -> void:
	_pending_battle_node = null
	_last_battle_result = ""


# =========================================================
# 内部实现
# =========================================================

## 发放战斗奖励
func _grant_battle_rewards(node: BattleNode) -> void:
	Log.d("[RunManager] _grant_battle_rewards 入口: node=%s" % (node.id if node else "null"))
	if character_stats == null:
		Log.d("[RunManager] character_stats 为空，跳过奖励")
		return
	# 金币奖励：节点固定值优先；为 0 时回退到 BattleConfig 的随机区间
	var gold_reward := node.rewards_gold
	if gold_reward <= 0 and node.battle_config != null:
		gold_reward = node.battle_config.get_gold_reward()
	if gold_reward > 0:
		character_stats.add_gold(gold_reward)
		Log.d("[RunManager] 金币奖励 +%d (当前=%d)" % [gold_reward, character_stats.gold])
	# 固定卡牌奖励
	Log.d("[RunManager] 固定卡牌奖励数量=%d" % node.rewards_cards.size())
	for card in node.rewards_cards:
		if card == null:
			continue
		var inst := CardInstance.from_template(card)
		if inst:
			character_stats.add_card_to_draw_pile(inst)
			Log.d("[RunManager] 已添加卡牌到 draw_pile: %s" % inst.id)
	# 随机卡牌奖励
	if not node.rewards_random_card_pool.is_empty():
		var pool := node.rewards_random_card_pool
		var pick_idx: int
		var rng := get_run_rng()
		if rng != null:
			pick_idx = rng.randi_range(0, pool.size() - 1)
		else:
			pick_idx = randi() % pool.size()
		var pick = pool[pick_idx]
		if pick != null:
			var inst := CardInstance.from_template(pick)
			if inst:
				character_stats.add_card_to_draw_pile(inst)
				Log.d("[RunManager] 随机卡牌奖励已添加: %s" % inst.id)
	Log.d("[RunManager] _grant_battle_rewards 完成: draw_pile=%d" % character_stats.draw_pile.size())


# =========================================================
# 信号回调
# =========================================================

func _ready() -> void:
	# 主菜单驱动流程：autoload 阶段不自动启动周目
	# 由 MainMenu 场景的按钮触发 start_new_demo_run() 或 load_saved_run()
	# 这里仅初始化基础资源（无操作），等待主菜单调用
	if run_state != null:
		# 已经在运行中（不应发生在 freshly-loaded project，但保险处理）
		Log.d("[RunManager] _ready: 发现已有 run_state，保持现状")
		return
	# 检查存档存在与否，仅日志记录，不自动恢复
	# SaveManager 注册顺序在 RunManager 之后，_ready 时可能尚未入树 → 延后一帧
	call_deferred("_log_save_status")


func _log_save_status() -> void:
	var save_mgr = _save_manager()
	if save_mgr != null and save_mgr.has_save():
		Log.d("[RunManager] 发现存档，等待玩家在主菜单选择是否加载")
	else:
		Log.d("[RunManager] 无存档，等待玩家在主菜单开始新游戏")


# =========================================================
# 塔罗牌接口 (v2 Demo 1.1 新增)
# =========================================================

## [LEGACY] 翻下一张塔罗牌（单张翻牌，旧流程）
## 新抽牌视图（Demo 1.4）不再调用此方法；仅保留给旧测试/兼容使用。
## 内部: 弹顶 → 应用 on_reveal_effect → 应用 on_reveal_manipulations (异步) → emit tarot_card_revealed
## 返回 TarotCard; 若 deck_pending 空返回 null
func reveal_next_tarot() -> TarotCard:
	if run_state == null or run_state.tarot_state == null:
		push_warning("[RunManager] reveal_next_tarot: 无活跃塔罗状态")
		return null
	var stage: TarotDeck = get_current_stage()
	var card: TarotCard = run_state.tarot_state.reveal_next(stage)
	if card == null:
		Log.s("塔罗牌堆已空, 无牌可翻", "TAROT")
		return null
	Log.s("翻开塔罗牌: %s (%s) - 进入节点 %s" % [card.display_name, card.card_id, card.entry_node_id], "TAROT")
	# 每翻出 1 张塔罗牌：已有天气/场地 -1；先 tick，再应用这张牌可能带来的新环境
	if run_state != null:
		run_state.tick_environment("tarot")
	if card.on_reveal_effect:
		card.on_reveal_effect.apply(character_stats)
		Log.d("[RunManager] 已应用 on_reveal_effect: %s" % card.card_id)
	if not card.on_reveal_manipulations.is_empty():
		await _execute_tarot_manipulations(card)
	Events.tarot_card_revealed.emit(card.card_id, run_state.tarot_state.current_stage_index)
	return card


## 获取当前 stage 的 TarotDeck
func get_current_stage() -> TarotDeck:
	if run_state == null or run_state.run_config == null:
		return null
	if run_state.tarot_state == null:
		return null
	var idx: int = run_state.tarot_state.current_stage_index
	if idx < 0 or idx >= run_state.run_config.stages.size():
		return null
	return run_state.run_config.stages[idx]


## 异步执行塔罗操控效果链
func _execute_tarot_manipulations(card: TarotCard) -> void:
	var EffectStackScript := preload("res://Core/Resolver/effect_stack.gd")
	var tarot_stack: EffectStack = EffectStackScript.new()
	var context := {
		"tarot_state": run_state.tarot_state,
		"run_config": run_state.run_config,
		"source_card_id": card.card_id,
		"character_stats": character_stats,
		"deck_manager": null,
		"player_controller": null,
	}
	for ce in card.on_reveal_manipulations:
		var script_path: String = ce.effect_script_path
		var script: Script = load(script_path)
		if script == null:
			push_warning("[RunManager] 无法加载 effect script: %s" % script_path)
			continue
		var effect: BaseEffect = script.new()
		effect.setup(ce.params)
		tarot_stack.push(effect, context)
	await tarot_stack.resolve_all()


## 公共接口：执行一组 ConfiguredEffect（探索/节点完成等）
func execute_effects(effects: Array, source_id: String = "", extra_context: Dictionary = {}) -> void:
	if effects.is_empty():
		return
	var EffectStackScript := preload("res://Core/Resolver/effect_stack.gd")
	var stack: EffectStack = EffectStackScript.new()
	var context := {
		"tarot_state": run_state.tarot_state if run_state != null else null,
		"run_config": run_state.run_config if run_state != null else null,
		"source_card_id": source_id,
		"character_stats": character_stats,
		"run_state": run_state,
		"deck_manager": null,
		"player_controller": null,
	}
	for key in extra_context.keys():
		context[key] = extra_context[key]
	for ce in effects:
		if ce == null:
			continue
		var script_path: String = ce.effect_script_path
		var script: Script = load(script_path)
		if script == null:
			push_warning("[RunManager] 无法加载 effect script: %s" % script_path)
			continue
		var effect: BaseEffect = script.new()
		effect.setup(ce.params)
		stack.push(effect, context)
	await stack.resolve_all()
	Log.d("[RunManager] 已执行 %d 个效果 (source=%s)" % [effects.size(), source_id])


## 公共接口：执行一组塔罗操控效果（供 ExplorationManager 选项选择时调用）
func execute_manipulations(manipulations: Array[ConfiguredEffect], source_id: String = "") -> void:
	if run_state == null or run_state.tarot_state == null:
		push_warning("[RunManager] execute_manipulations: 无活跃塔罗状态")
		return
	await execute_effects(manipulations, source_id)


## 获取当前塔罗牌(已翻未消化)
func get_current_tarot_card() -> TarotCard:
	if run_state == null or run_state.tarot_state == null:
		return null
	var id: String = run_state.tarot_state.current_card_id
	if id.is_empty() and not run_state.tarot_state.deck_consuming.is_empty():
		id = run_state.tarot_state.deck_consuming.back()
	if id.is_empty():
		return null
	var card_id := TarotState.card_id_of(id)
	var stage: TarotDeck = get_current_stage()
	if stage != null:
		var card := stage.get_card_by_id(card_id)
		if card != null:
			return card
	# 隐藏塔罗牌不在当前 stage 的 cards 里，回退到周目范围查找
	return find_tarot_card_anywhere(card_id)


## 在周目范围内按 card_id 查塔罗牌
func find_tarot_card_anywhere(card_id: String) -> TarotCard:
	if run_state == null or run_state.run_config == null:
		return null
	return run_state.run_config.find_tarot_card_anywhere(card_id)


## 获取牌堆剩余牌数(UI 用)
func get_pending_deck_count() -> int:
	if run_state == null or run_state.tarot_state == null:
		return 0
	return run_state.tarot_state.get_pending_count()


## 获取已翻开历史牌(UI strip 用)
func get_revealed_deck_cards() -> Array:
	if run_state == null or run_state.tarot_state == null:
		return []
	var stage: TarotDeck = get_current_stage()
	if stage == null:
		return []
	var result: Array = []
	for id in run_state.tarot_state.deck_revealed:
		var c: TarotCard = stage.get_card_by_id(TarotState.card_id_of(id))
		if c != null:
			result.append(c)
	for id in run_state.tarot_state.deck_consuming:
		var c: TarotCard = stage.get_card_by_id(TarotState.card_id_of(id))
		if c != null:
			result.append(c)
	return result


## 本关是否完成
func is_current_stage_complete() -> bool:
	if run_state == null or run_state.tarot_state == null:
		return false
	return run_state.tarot_state.is_stage_complete()


## 从 CampaignData 构建 RunConfig（数据驱动，Demo 1.2）
func _build_run_config_from_campaign(campaign: CampaignData) -> RunConfig:
	if campaign == null:
		push_error("[RunManager] _build_run_config_from_campaign: campaign 为空")
		return RunConfig.new()
	var config := RunConfig.new()
	config.run_id = campaign.campaign_id
	config.display_name = campaign.display_name
	config.character_data = campaign.character_data
	config.starting_gold = campaign.starting_gold
	config.max_deck_size = campaign.max_deck_size
	var stages: Array[TarotDeck] = []
	for stage_cfg in campaign.stages:
		var deck_path: String = stage_cfg.get("deck_path", "")
		if deck_path.is_empty():
			push_warning("[RunManager] 关卡 %s 的 deck_path 为空，跳过" % stage_cfg.get("stage_id", "?"))
			continue
		var deck: TarotDeck = load(deck_path)
		if deck == null:
			push_warning("[RunManager] 无法加载 TarotDeck: %s" % deck_path)
			continue
		stages.append(deck)
		Log.d("[RunManager] 已加载关卡: %s (%s) — %d 张牌" % [
			stage_cfg.get("stage_id", "?"),
			stage_cfg.get("display_name", "?"),
			deck.cards.size()
		])
	config.stages = stages
	# RunConfig.start_stage_id 匹配的是 TarotDeck.deck_id
	# CampaignData.stages[].stage_id 是剧本层面的 ID，可能与 deck_id 不同
	# 因此优先用第一张牌堆的 deck_id 作为 start_stage_id
	if not stages.is_empty():
		config.start_stage_id = stages[0].deck_id
	config.nodes = []
	config.special_tarot_pool.assign(TAROT_HIDDEN_REGISTRY.all_values())
	Log.s("周目配置已构建: %s (%d 关)" % [campaign.display_name, stages.size()], "SYSTEM")
	return config


## 兼容入口（Demo 1.1 旧代码调用）— 默认用界之门剧本
func _build_test_run_config() -> RunConfig:
	return _build_run_config_from_campaign(GATE_OF_BOUNDARY_CAMPAIGN)


# =========================================================
# 种子接口 (Demo 1.4)
# =========================================================

## 生成一个随机种子（供主菜单"随机"按钮）
func roll_seed() -> int:
	return RunSeed.roll()


## 当前周目的种子展示文本（无周目时返回空）
func get_current_seed_text() -> String:
	if run_state == null:
		return ""
	if not run_state.run_seed_text.is_empty():
		return run_state.run_seed_text
	return str(run_state.run_seed)


## 当前周目的种子整数
func get_current_seed() -> int:
	if run_state == null:
		return 0
	return run_state.run_seed
