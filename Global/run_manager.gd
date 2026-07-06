extends Node

# =========================================================
# 周目管理器 (Autoload: RunManager)
# 职责：周目生命周期管理——创建/加载/结束周目，场景切换调度
#   - 持有 RunState（流程进度）+ CharacterStats（角色状态），跨场景持久
#   - 探索场景 ↔ 战斗场景切换的中枢
#   - 战斗结束后同步 CharacterStats 并返回探索场景
#
# 信号流：
#   start_new_run() → 创建状态 → change_scene(exploration)
#   [探索中] BattleNode → start_battle() → change_scene(battle)
#   [战斗中] VictoryScreen → on_battle_resolved() → sync → change_scene(exploration)
#   [探索中] next_node_id 为空 → run_completed
# =========================================================

# -------------------------
# 常量
# -------------------------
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
	run_state = null
	character_stats = null
	_pending_battle_node = null
	_last_battle_result = ""


# =========================================================
# 场景切换
# =========================================================

## 切换到探索场景
func _transition_to_exploration() -> void:
	get_tree().change_scene_to_file(EXPLORATION_SCENE)


## 切换到战斗场景
func start_battle(node: BattleNode) -> void:
	_pending_battle_node = node
	Log.d("[RunManager] 进入战斗: %s (next=%s)" % [
		node.battle_config.battle_id if node.battle_config else "?",
		node.victory_next_node
	])
	get_tree().change_scene_to_file(BATTLE_SCENE)


## 战斗结束回调（由 VictoryScreen 调用）
func on_battle_resolved(result: String) -> void:
	_last_battle_result = result
	Log.d("[RunManager] 战斗结束: %s" % result)

	# 发放奖励（仅胜利时）
	if result == "Victorious!" and _pending_battle_node != null:
		_grant_battle_rewards(_pending_battle_node)

	# 返回探索场景
	# ExplorationManager._ready() 会读取 _last_battle_result 继续流程
	_transition_to_exploration()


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
	if character_stats == null:
		return
	# 金币奖励
	if node.rewards_gold > 0:
		character_stats.add_gold(node.rewards_gold)
	# 固定卡牌奖励
	for card in node.rewards_cards:
		if card == null:
			continue
		var inst := CardInstance.from_template(card)
		if inst:
			character_stats.add_card_to_draw_pile(inst)
	# 随机卡牌奖励
	if not node.rewards_random_card_pool.is_empty():
		var pick := node.rewards_random_card_pool[randi() % node.rewards_random_card_pool.size()]
		if pick != null:
			var inst := CardInstance.from_template(pick)
			if inst:
				character_stats.add_card_to_draw_pile(inst)
	# 统计
	character_stats.add_stat("battles_won", 1)
	Log.d("[RunManager] 奖励发放: 金币+%d, 卡牌=%d" % [
		node.rewards_gold, node.rewards_cards.size()
	])


# =========================================================
# 信号回调
# =========================================================

func _ready() -> void:
	# 开发模式：无活跃周目时自动启动测试周目
	# 生产模式应由主菜单调用 start_new_run()
	if run_state == null:
		_start_test_run()


## 启动测试周目（匹配Demo1.0策划案10节点流程）
func _start_test_run() -> void:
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

	# 创建角色状态（不调用 change_scene，因为主场景还没加载）
	character_stats = CHARACTER_STATS_SCRIPT.new()
	character_stats.init_from_data(config.character_data)

	# 创建周目状态
	run_state = RunState.new()
	run_state.init(config)

	Log.d("[RunManager] ====== Demo 1.0 周目已启动: %s ======" % config.display_name)
	Log.d("[RunManager] 流程: 序幕→村民事件→教学战→符文选择→伏击战→商店→精英战→笔记→BOSS战→结算")
	Log.d("[RunManager] 等待主场景加载...")
