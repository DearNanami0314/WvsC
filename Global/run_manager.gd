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

	# 1. 创建角色状态
	character_stats = CHARACTER_STATS_SCRIPT.new()
	character_stats.init_from_data(run_config.character_data)
	# 覆盖初始金币
	if run_config.starting_gold > 0:
		character_stats.gold = run_config.starting_gold

	# 2. 创建周目状态
	run_state = RunState.new()
	run_state.init(run_config)

	# 3. 切换到探索场景
	Log.d("[RunManager] ====== 新周目开始: %s ======" % run_config.display_name)
	_transition_to_exploration()


## 主菜单调用 — 启动新的 Demo 周目（封装 _build_test_run_config + start_new_run）
func start_new_demo_run() -> void:
	var config := _build_test_run_config()
	character_stats = CHARACTER_STATS_SCRIPT.new()
	character_stats.init_from_data(config.character_data)
	if character_stats.loop_count == 0:
		character_stats.loop_count = 1
	run_state = RunState.new()
	run_state.init(config)
	Log.s("新周目已启动：%s" % config.display_name, "SYSTEM")
	_transition_to_exploration()


## 主菜单调用 — 从存档加载周目（返回是否成功）
func load_saved_run() -> bool:
	if not SaveManager.has_save():
		Log.d("[RunManager] 没有存档可加载")
		return false

	var save_data := SaveManager.load_game()
	if save_data.is_empty():
		return false

	var config := _build_test_run_config()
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


## 加载周目（从存档）
func load_run(run_save: Dictionary, character_save: Dictionary, run_config: RunConfig) -> void:
	run_state = RunState.new()
	run_state.run_config = run_config
	run_state.load_from_save(run_save)

	character_stats = CHARACTER_STATS_SCRIPT.new()
	character_stats.load_from_save(character_save)

	Log.d("[RunManager] ====== 周目已加载: %s (当前节点=%s) ======" % [
		run_config.display_name, run_state.current_node_id
	])
	_transition_to_exploration()


## 结束周目
func end_run() -> void:
	Log.d("[RunManager] ====== 周目结束 ======")
	# 周目结束删除存档（通关或死亡后不保留）
	SaveManager.delete_save()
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
	SaveManager.save_game()
	call_deferred("_do_change_scene", BATTLE_SCENE)


## 战斗结束回调（由 VictoryScreen 调用）
func on_battle_resolved(result: String) -> void:
	Log.d("[RunManager] ====== on_battle_resolved 入口: result=%s ======" % result)
	_last_battle_result = result
	Log.d("[RunManager] _last_battle_result 已设置: %s" % _last_battle_result)
	Log.d("[RunManager] _pending_battle_node=%s" % str(_pending_battle_node))

	# 发放奖励（仅胜利时）
	if result == "Victorious!" and _pending_battle_node != null:
		Log.d("[RunManager] 开始发放奖励...")
		_grant_battle_rewards(_pending_battle_node)
		Log.d("[RunManager] 奖励发放完成")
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
	# 金币奖励
	if node.rewards_gold > 0:
		character_stats.add_gold(node.rewards_gold)
		Log.d("[RunManager] 金币奖励 +%d (当前=%d)" % [node.rewards_gold, character_stats.gold])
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
		var pick := node.rewards_random_card_pool[randi() % node.rewards_random_card_pool.size()]
		if pick != null:
			var inst := CardInstance.from_template(pick)
			if inst:
				character_stats.add_card_to_draw_pile(inst)
				Log.d("[RunManager] 随机卡牌奖励已添加: %s" % inst.id)
	# 统计
	character_stats.add_stat("battles_won", 1)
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
	if SaveManager.has_save():
		Log.d("[RunManager] 发现存档，等待玩家在主菜单选择是否加载")
	else:
		Log.d("[RunManager] 无存档，等待玩家在主菜单开始新游戏")


## 构建测试周目配置（启动新周目和加载存档共用）
func _build_test_run_config() -> RunConfig:
	var config := RunConfig.new()
	config.run_id = "demo_run"
	config.display_name = "荒芜村庄调查（Demo 1.0）"
	config.character_data = MERLIN_DATA
	config.start_node_id = "prologue"

	# 1. 序幕：圆桌厅堂（叙事）
	var n1 := NarrativeNode.new()
	n1.id = "prologue"
	n1.display_name = "圆桌厅堂"
	n1.narrative_text = "你站在古朴的木制大厅中，壁炉燃烧，书架林立。\n\n梅林接到调查荒芜村庄古神低语的任务。在这里，你学会了卡牌的力量。\n\n点击「继续」出发。"
	n1.speaker = "旁白"
	n1.background = BG_HALL
	n1.next_node_id = "villager_event"

	# 2. 第一幕：恐慌的村民（选择 — 仅1选项）
	var n2 := ChoiceNode.new()
	n2.id = "villager_event"
	n2.display_name = "恐慌的村民"
	n2.event_text = "一个受伤的村民倒在路边：「它们……在雾里……不要被低语腐蚀……」"
	n2.background = BG_VILLAGER
	n2.next_node_id = "battle_1"
	var cont_opt := ExploreOption.new()
	cont_opt.label = "继续前进"
	n2.options = [cont_opt]

	# 3. 第一幕：教学战斗（2村民）
	var n3 := BattleNode.new()
	n3.id = "battle_1"
	n3.display_name = "被侵蚀的村民"
	n3.battle_config = VILLAGER_BATTLE_CONFIG
	n3.victory_next_node = "rune_event"
	n3.defeat_next_node = ""
	n3.rewards_gold = 5

	# 4. 第一幕：神秘符文（选择 — 研究/忽略）
	var n4 := ChoiceNode.new()
	n4.id = "rune_event"
	n4.display_name = "神秘符文"
	n4.event_text = "道路中央浮现一道发光的符文。研究它可以获得抽牌增益，但需要消耗2张牌。"
	n4.background = BG_SIGN
	n4.next_node_id = "battle_2"
	var study_opt := ExploreOption.new()
	study_opt.label = "研究符文（消耗2张牌，每回合抽牌+1）"
	var study_eff := StatEffect.new()
	study_eff.discard_from_draw = 2
	study_eff.add_modifiers = {"cards_per_turn": 1}
	study_eff.set_flags = PackedStringArray(["rune_studied"])
	study_opt.effect = study_eff
	var ignore_opt := ExploreOption.new()
	ignore_opt.label = "忽略符文"
	n4.options = [study_opt, ignore_opt]

	# 5. 第二幕：常规战斗（村民+深潜者）
	var n5 := BattleNode.new()
	n5.id = "battle_2"
	n5.display_name = "伏击"
	n5.battle_config = VILLAGER_DEEPONE_BATTLE_CONFIG
	n5.victory_next_node = "shop"
	n5.defeat_next_node = ""
	n5.rewards_gold = 8

	# 6. 第二幕：流浪商人（商店）
	var shop_data := ShopData.new()
	shop_data.card_pool = [CARD_HEARTS_Q, CARD_SPADES_K, CARD_CLUBS_J]
	shop_data.card_prices = [10, 12, 8]
	shop_data.delete_cost = 5
	shop_data.max_deletes = 2
	var n6 := ShopNode.new()
	n6.id = "shop"
	n6.display_name = "流浪商人"
	n6.background = BG_CAMPFIRE
	n6.shop_data = shop_data
	n6.next_node_id = "elite_battle"

	# 7. 第二幕：精英战（狂信者祭司）
	var n7 := BattleNode.new()
	n7.id = "elite_battle"
	n7.display_name = "狂信者祭司"
	n7.battle_config = ELITE_PRIEST_BATTLE_CONFIG
	n7.victory_next_node = "notes"
	n7.defeat_next_node = ""
	n7.rewards_gold = 15
	n7.rewards_cards = [CARD_HEARTS_Q]

	# 8. 第三幕：失败者笔记（叙事 — 设置BOSS弱点flag）
	var n8 := NarrativeNode.new()
	n8.id = "notes"
	n8.display_name = "失败者笔记"
	n8.narrative_text = "你在祭坛入口发现一本发光的笔记。记载揭示：当邪魔实体陷入痛苦（生命值低于50%），其防御瓦解，你造成的伤害增加。\n\n（获得情报：BOSS二阶段弱点暴露）"
	n8.speaker = "旁白"
	n8.background = BG_NOTE
	n8.completion_flags = PackedStringArray(["boss_weak_exposed"])
	n8.next_node_id = "boss"

	# 9. 第三幕：BOSS战（千面之魔触须）
	var n9 := BattleNode.new()
	n9.id = "boss"
	n9.display_name = "千面之魔的试炼"
	n9.battle_config = TEST_BATTLE_CONFIG
	n9.victory_next_node = "settlement"
	n9.defeat_next_node = ""
	n9.rewards_gold = 30

	# 10. 结算
	var n10 := SettlementNode.new()
	n10.id = "settlement"
	n10.display_name = "冒险结束"
	n10.settlement_title = "冒险结束"
	n10.settlement_subtitle = "感谢体验《法师大战克苏鲁》Demo\n无尽模式即将开启"
	n10.next_node_id = ""

	config.nodes = [n1, n2, n3, n4, n5, n6, n7, n8, n9, n10]
	return config
