extends Node

# =========================================================
# 奖励系统回归测试 (Demo 1.8-P4)
# 覆盖：档案/池/BUFF 数据、三选一、三种掉落、池并集、
#       发放金币/卡/技能/BUFF、技能槽位、BUFF 持续/存档
# =========================================================

const RewardServiceScript := preload("res://Core/Rewards/reward_service.gd")
const PROFILE_REGISTRY := preload("res://Generated/reward_profile_registry.gd")
const POOL_REGISTRY := preload("res://Generated/reward_pool_registry.gd")
const BUFF_REGISTRY := preload("res://Generated/battle_buff_registry.gd")
const ENEMY_REGISTRY := preload("res://Generated/enemy_registry.gd")
const MERLIN := preload("res://Data/merlin.tres")
const SWIFT_STRIKE := preload("res://Data/Skills/swift_strike.tres")
const MERLIN_PAIR := preload("res://Data/Skills/merlin_pair_heal.tres")
const SPADES_A := preload("res://Data/Cards/spades_a.tres")
const DEVIL_PROFILE := preload("res://Data/Rewards/Profiles/devil_battle.tres")
const DEATH_PROFILE := preload("res://Data/Rewards/Profiles/death_battle.tres")
const WORLD_PROFILE := preload("res://Data/Rewards/Profiles/world_battle.tres")
const FLAME_BUFF := preload("res://Data/Rewards/Buffs/flame_blessing.tres")

var _failures := 0


class StubPoolRegistry:
	var pools: Dictionary = {}

	func get_entry(id: String):
		return pools.get(id)


func _ready() -> void:
	Log.d("[test_rewards] ====== START ======")
	_test_data()
	_test_pool_weights()
	_test_reward_screen()
	_test_devil_bundle()
	_test_death_bundle()
	_test_world_bundle()
	_test_grant()
	_test_buff()
	await _test_buff_battle_start()

	Log.d("[test_rewards] ====== END ======")
	if _failures > 0:
		Log.d("[test_rewards] FAIL: %d case(s)" % _failures)
		get_tree().quit(1)
		return
	Log.d("[test_rewards] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


# =========================================================
# 数据
# =========================================================

func _test_data() -> void:
	_assert_eq("奖励档案数量", str(PROFILE_REGISTRY.all_entries().size()), "3")
	_assert_eq("奖励池数量", str(POOL_REGISTRY.all_entries().size()), "10")
	_assert_eq("BUFF 数量", str(BUFF_REGISTRY.all_entries().size()), "3")
	_assert_true("恶魔档案存在", DEVIL_PROFILE != null)
	_assert_true("死神档案存在", DEATH_PROFILE != null)
	_assert_true("世界档案存在", WORLD_PROFILE != null)

	var boss = ENEMY_REGISTRY.get_entry("boss_tentacle")
	_assert_eq("Boss 奖励分类", str(boss.type), "eldritch")

	var devil_card = load("res://Data/Tarot/stage1_abyss_whispers/cards/card_devil.tres")
	_assert_true("恶魔塔罗绑定档案", devil_card != null and devil_card.reward_profile != null)
	var world_card = load("res://Data/Tarot/stage1_abyss_whispers/cards/card_world.tres")
	_assert_true("世界塔罗绑定档案", world_card != null and world_card.reward_profile != null)
	var reward_scene = load("res://Scenes/Battle/reward_screen.tscn")
	_assert_true("奖励界面可加载", reward_scene != null)
	var hidden_death = load("res://Data/Tarot/hidden/cards/card_death_1.tres")
	_assert_true("隐藏死神绑定档案", hidden_death != null and hidden_death.reward_profile != null)


func _test_pool_weights() -> void:
	var common := RewardPoolData.new()
	common.id = "test_common"
	common.kind = RewardPoolData.Kind.Card
	common.explicit_ids = PackedStringArray(["spades_a"])
	common.rarity_weights = "Common:90|Rare:10"

	var rare := RewardPoolData.new()
	rare.id = "test_rare"
	rare.kind = RewardPoolData.Kind.Card
	rare.explicit_ids = PackedStringArray(["spades_k"])
	rare.rarity_weights = "Common:10|Rare:90"

	# 与 common 重叠，但权重更低：并集应保留 common 的 90
	var overlap := RewardPoolData.new()
	overlap.id = "test_overlap"
	overlap.kind = RewardPoolData.Kind.Card
	overlap.explicit_ids = PackedStringArray(["spades_a"])
	overlap.rarity_weights = "Common:20|Rare:1"

	var reg := StubPoolRegistry.new()
	reg.pools = {"test_common": common, "test_rare": rare, "test_overlap": overlap}
	var merged: Dictionary = RewardServiceScript._collect_candidates(
		["test_common", "test_rare", "test_overlap"], "card", reg
	)
	var items: Array = merged.get("items", [])
	var weights: Dictionary = merged.get("weights", {})
	_assert_eq("并集候选去重", str(items.size()), "2")
	_assert_eq("并集保留各池权重(稀有权重)", str(int(weights.get("card:spades_k", -1))), "90")
	_assert_eq("并集重叠候选取最高权重", str(int(weights.get("card:spades_a", -1))), "90")

	var picked: Array = RewardServiceScript._pick_candidates(
		["test_common", "test_rare", "test_overlap"], "card", 2, _rng(), reg
	)
	_assert_eq("并集抽取数量", str(picked.size()), "2")
	_assert_true("并集抽取不重复", picked.size() == 2 and picked[0] != picked[1])


func _test_reward_screen() -> void:
	var scene = load("res://Scenes/Battle/reward_screen.tscn")
	if scene == null:
		_assert_true("奖励界面可加载", false)
		return
	var rs = scene.instantiate()
	add_child(rs)
	rs.show_bundle({
		"gold": 0,
		"cards": [],
		"skills": [],
		"buffs": [],
		"groups": [{
			"kind": "card",
			"candidates": [SPADES_A],
			"pick_count": 1,
			"skippable": true,
			"label": "测试三选一",
		}],
	}, {}, "Victorious!")
	_assert_true("奖励界面可显示", rs.visible)
	rs.queue_free()


# =========================================================
# 构建
# =========================================================

func _test_devil_bundle() -> void:
	var rng := _rng()
	var tarot := TarotCard.new()
	tarot.reward_profile = DEVIL_PROFILE
	var cfg := BattleConfig.new()
	cfg.gold_reward_min = 10
	cfg.gold_reward_max = 10
	var enemy := _enemy("humanoid")
	var bundle: Dictionary = RewardServiceScript.build_bundle(cfg, null, tarot, [enemy], rng)
	_assert_eq("恶魔基础金币", str(bundle.gold), "10")
	_assert_eq("恶魔选择组数量", str(bundle.groups.size()), "1")
	if bundle.groups.size() == 1:
		var g: Dictionary = bundle.groups[0]
		_assert_eq("恶魔三选一类型", str(g.kind), "card")
		_assert_eq("恶魔候选数量", str(g.candidates.size()), "3")
		_assert_eq("恶魔 pick", str(g.pick_count), "1")
		_assert_true("恶魔可跳过", bool(g.skippable))


func _test_death_bundle() -> void:
	var rng := _rng()
	var tarot := TarotCard.new()
	tarot.reward_profile = DEATH_PROFILE
	var cfg := BattleConfig.new()
	cfg.gold_reward_min = 15
	cfg.gold_reward_max = 15
	var bundle: Dictionary = RewardServiceScript.build_bundle(cfg, null, tarot, [_enemy("cultist")], rng)
	_assert_eq("死神选择组数量", str(bundle.groups.size()), "2")
	if bundle.groups.size() == 2:
		_assert_eq("死神第一组", str(bundle.groups[0].kind), "buff")
		_assert_eq("死神第二组", str(bundle.groups[1].kind), "card")
		_assert_true("死神 BUFF 候选 ≥1", bundle.groups[0].candidates.size() >= 1)


func _test_world_bundle() -> void:
	var rng := _rng()
	var tarot := TarotCard.new()
	tarot.reward_profile = WORLD_PROFILE
	var cfg := BattleConfig.new()
	cfg.gold_reward_min = 30
	cfg.gold_reward_max = 30
	var bundle: Dictionary = RewardServiceScript.build_bundle(cfg, null, tarot, [_enemy("eldritch")], rng)
	_assert_eq("世界选择组数量", str(bundle.groups.size()), "1")
	if bundle.groups.size() == 1:
		var g: Dictionary = bundle.groups[0]
		_assert_eq("世界三选一类型", str(g.kind), "skill")
		_assert_eq("世界候选数量", str(g.candidates.size()), "3")
		for s in g.candidates:
			_assert_true("技能有槽位", not str(s.get_slot_name()).is_empty())


# =========================================================
# 发放
# =========================================================

func _test_grant() -> void:
	var stats := CharacterStats.new()
	stats.init_from_data(MERLIN)
	stats.gold = 0
	stats.skill_slots["PAIR"] = MERLIN_PAIR
	stats.skills.assign(stats.skill_slots.values())

	var candidate := SPADES_A
	var bundle := {
		"gold": 5,
		"cards": [],
		"skills": [],
		"buffs": [],
		"groups": [{
			"kind": "card",
			"candidates": [candidate],
			"pick_count": 1,
			"skippable": true,
			"label": "选择 1 张卡牌",
		}],
	}
	var before_cards := stats.draw_pile.size()
	var summary: Dictionary = RewardServiceScript.grant(bundle, {0: [candidate]}, stats)
	_assert_eq("发放金币", str(summary.gold), "5")
	_assert_eq("发放卡牌", str(summary.cards), "1")
	_assert_eq("牌堆 +1", str(stats.draw_pile.size() - before_cards), "1")

	# 技能发放：固定槽位
	var skill_bundle := {
		"gold": 0, "cards": [], "buffs": [],
		"skills": [SWIFT_STRIKE],
		"groups": [],
	}
	RewardServiceScript.grant(skill_bundle, {}, stats)
	_assert_true("技能替换 PAIR 槽位", stats.skill_slots.get("PAIR") == SWIFT_STRIKE)

	# BUFF 发放
	var buff_bundle := {
		"gold": 0, "cards": [], "skills": [],
		"buffs": [FLAME_BUFF],
		"groups": [],
	}
	RewardServiceScript.grant(buff_bundle, {}, stats)
	_assert_eq("BUFF 已添加", str(stats.active_buffs.size()), "1")
	_assert_eq("BUFF 持续 3 场", str(stats.get_buff_remaining("flame_blessing")), "3")


# =========================================================
# BUFF
# =========================================================

func _test_buff() -> void:
	var stats := CharacterStats.new()
	stats.base_cards_per_turn = 5
	var buff := BattleBuffData.new()
	buff.id = "test_draw"
	buff.buff_name = "测试抽牌"
	buff.duration_battles = 2
	buff.modifiers = {"cards_per_turn": 1}

	stats.add_buff(buff)
	_assert_eq("BUFF 修改器生效", str(stats.get_cards_per_turn()), "6")
	_assert_eq("BUFF 剩余 2", str(stats.get_buff_remaining("test_draw")), "2")

	stats.tick_buffs_after_battle()
	_assert_eq("BUFF 剩余 1", str(stats.get_buff_remaining("test_draw")), "1")
	_assert_eq("BUFF 仍生效", str(stats.get_cards_per_turn()), "6")

	stats.tick_buffs_after_battle()
	_assert_eq("BUFF 到期移除", str(stats.active_buffs.size()), "0")
	_assert_eq("BUFF 修改器撤销", str(stats.get_cards_per_turn()), "5")

	# 存档往返
	var stats2 := CharacterStats.new()
	stats2.add_buff(FLAME_BUFF)
	var save := stats2.export_save()
	var stats3 := CharacterStats.new()
	stats3.load_from_save(save)
	_assert_eq("BUFF 存档往返", str(stats3.get_buff_remaining("flame_blessing")), "3")


func _test_buff_battle_start() -> void:
	var stats := CharacterStats.new()
	stats.init_from_data(MERLIN)
	stats.add_buff(FLAME_BUFF)

	var scene = load("res://Battle/battle.tscn")
	if scene == null:
		_assert_true("battle.tscn 可加载", false)
		return
	var battle = scene.instantiate()
	battle.character_stats = stats
	add_child(battle)
	await get_tree().create_timer(2.0).timeout

	var sc = battle.player_controller.get_node_or_null("StatusComponent")
	_assert_true("玩家有状态组件", sc != null)
	if sc != null:
		_assert_true("BUFF 开场施加力量", sc.get_status_stacks("strength") >= 1)

	battle.queue_free()
	await get_tree().process_frame


# =========================================================
# 辅助
# =========================================================

func _rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	return rng


func _enemy(type: String) -> EnemyData:
	var e := EnemyData.new()
	e.id = "test_%s" % type
	e.enemy_name = type
	e.type = type
	return e


# =========================================================
# 断言
# =========================================================

func _assert_true(label: String, cond: bool) -> void:
	if cond:
		Log.d("  PASS %s" % label)
	else:
		_failures += 1
		Log.d("  FAIL %s (期望 true)" % label)


func _assert_eq(label: String, actual: Variant, expected: Variant) -> void:
	if str(actual) == str(expected):
		Log.d("  PASS %s" % label)
	else:
		_failures += 1
		Log.d("  FAIL %s: actual=%s expected=%s" % [label, str(actual), str(expected)])
