extends Node

# =========================================================
# 怪物出招规划器 + 敌人数据 单元测试 (Demo 1.4)
# 验证：
#   - 各牌型凑牌（单/对/三/四/顺/同花/葫芦，含 A 高低位）
#   - 规划按技能优先级选择
#   - 4 个敌人 .tres 可加载且技能表非空
# 用法：godot --headless --path . res://tests/test_enemy_turn_planner.tscn
# =========================================================

const PlannerScript := preload("res://Core/Combat/enemy_turn_planner.gd")
const EnemySkillScript := preload("res://CustomResources/enemy_skill.gd")
const PatternTypesScript := preload("res://Core/Pattern/pattern_types.gd")

var _failures := 0


func _card(suit: int, rank: int) -> CardData:
	var c := CardData.new()
	c.suit = suit as CardData.Suit
	c.rank = rank
	c.id = "%d_%d" % [suit, rank]
	c.display_name = c.get_short_text()
	return c


func _skill(id: String, pattern: int, priority: int):
	var s = EnemySkillScript.new()
	s.id = id
	s.skill_name = id
	s.pattern_type = pattern
	s.priority = priority
	return s


func _ready() -> void:
	Log.d("[test_enemy_turn_planner] ====== START ======")
	_failures = 0
	var planner = PlannerScript.new()

	# --- 单牌型 ---
	_test_pair(planner)
	_test_three(planner)
	_test_four(planner)
	_test_straight(planner)
	_test_straight_ace_high(planner)
	_test_flush(planner)
	_test_full_house(planner)

	# --- 规划与优先级 ---
	_test_plan_priority(planner)
	_test_plan_consumes_all(planner)
	_test_allowed_suits(planner)

	# --- 敌人技能表加载 ---
	_test_enemy_assets()

	Log.d("[test_enemy_turn_planner] ====== END ======")
	if _failures > 0:
		Log.d("[test_enemy_turn_planner] FAIL: %d cases" % _failures)
		get_tree().quit(1)
	else:
		Log.d("[test_enemy_turn_planner] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _test_pair(p: EnemyTurnPlanner) -> void:
	var used = p.try_form(PatternTypesScript.Type.PAIR, [_card(0, 5), _card(1, 5), _card(2, 7)])
	_assert_eq("对子凑出 2 张", str(used.size()), "2")


func _test_three(p: EnemyTurnPlanner) -> void:
	var used = p.try_form(PatternTypesScript.Type.THREE_OF_A_KIND, [_card(0, 5), _card(1, 5), _card(2, 5)])
	_assert_eq("三条凑出 3 张", str(used.size()), "3")


func _test_four(p: EnemyTurnPlanner) -> void:
	var used = p.try_form(PatternTypesScript.Type.FOUR_OF_A_KIND, [_card(0, 5), _card(1, 5), _card(2, 5), _card(3, 5)])
	_assert_eq("四条凑出 4 张", str(used.size()), "4")


func _test_straight(p: EnemyTurnPlanner) -> void:
	var used = p.try_form(PatternTypesScript.Type.STRAIGHT, [
		_card(0, 5), _card(1, 6), _card(2, 7), _card(3, 8), _card(0, 9), _card(1, 2)
	])
	_assert_eq("顺子凑出 5 张", str(used.size()), "5")


func _test_straight_ace_high(p: EnemyTurnPlanner) -> void:
	var used = p.try_form(PatternTypesScript.Type.STRAIGHT, [
		_card(0, 10), _card(1, 11), _card(2, 12), _card(3, 13), _card(0, 1)
	])
	_assert_eq("A 高位顺子凑出 5 张", str(used.size()), "5")


func _test_flush(p: EnemyTurnPlanner) -> void:
	var used = p.try_form(PatternTypesScript.Type.FLUSH, [
		_card(0, 2), _card(0, 5), _card(0, 7), _card(0, 9), _card(0, 11), _card(1, 3)
	])
	_assert_eq("同花凑出 5 张", str(used.size()), "5")


func _test_full_house(p: EnemyTurnPlanner) -> void:
	var used = p.try_form(PatternTypesScript.Type.FULL_HOUSE, [
		_card(0, 5), _card(1, 5), _card(2, 5), _card(0, 9), _card(1, 9), _card(2, 2)
	])
	_assert_eq("葫芦凑出 5 张", str(used.size()), "5")


func _test_plan_priority(p: EnemyTurnPlanner) -> void:
	var hand := [_card(0, 5), _card(1, 5), _card(2, 3), _card(3, 7)]
	var skills := [
		_skill("single", PatternTypesScript.Type.SINGLE, 10),
		_skill("pair", PatternTypesScript.Type.PAIR, 20),
	]
	var plan = p.plan(hand, skills)
	_assert_true("规划非空", plan.size() > 0)
	if plan.size() > 0:
		_assert_eq("优先用对子", str(plan[0].skill.id), "pair")


func _test_plan_consumes_all(p: EnemyTurnPlanner) -> void:
	var hand := [_card(0, 5), _card(1, 6), _card(2, 7), _card(3, 8), _card(0, 9)]
	var skills := [
		_skill("single", PatternTypesScript.Type.SINGLE, 10),
		_skill("straight", PatternTypesScript.Type.STRAIGHT, 40),
	]
	var plan = p.plan(hand, skills)
	var used_total := 0
	for e in plan:
		used_total += (e.cards as Array).size()
	_assert_eq("规划消耗全部手牌", str(used_total), "5")
	_assert_eq("优先用顺子", str(plan[0].skill.id), "straight")


func _test_allowed_suits(p: EnemyTurnPlanner) -> void:
	var skill = _skill("spider_silk_attack", PatternTypesScript.Type.SINGLE, 10)
	skill.allowed_suits = PackedStringArray(["SPADE", "CLUB"])
	var hand := [_card(1, 5), _card(3, 7), _card(0, 9)]
	var plan = p.plan(hand, [skill])
	_assert_true("花色限制规划非空", not plan.is_empty())
	if not plan.is_empty():
		var used: Array = plan[0].cards
		_assert_eq("只抽允许花色", str((used[0] as CardData).suit), str(CardData.Suit.SPADE))
	_assert_true("无允许花色时不抽", p.try_form(PatternTypesScript.Type.SINGLE, [_card(1, 5), _card(3, 7)], skill).is_empty())

	var gather = load("res://Data/EnemySkills/gather_silk.tres")
	_assert_true("聚丝已生成", gather != null)
	if gather != null:
		_assert_eq("聚丝为单张", str(gather.pattern_type), str(PatternTypesScript.Type.SINGLE))
		_assert_eq("聚丝花色数", str(gather.allowed_suits.size()), "2")
		_assert_eq("聚丝目标自身", str(gather.target_type), str(EnemySkillScript.TargetType.SELF))
		_assert_eq("聚丝护甲效果数", str(gather.effects.size()), "1")
		if not gather.effects.is_empty():
			_assert_eq("聚丝护甲表达式", str(gather.effects[0].params.get("amount_expr", "")), "info.same_type_enemy_count")

	var bind = load("res://Data/EnemySkills/bind_knot.tres")
	_assert_true("结绳已生成", bind != null)
	if bind != null:
		_assert_eq("结绳为单张", str(bind.pattern_type), str(PatternTypesScript.Type.SINGLE))
		_assert_eq("结绳花色数", str(bind.allowed_suits.size()), "2")
		_assert_eq("结绳目标玩家", str(bind.target_type), str(EnemySkillScript.TargetType.PLAYER))
		_assert_eq("结绳效果数", str(bind.effects.size()), "2")
		if bind.effects.size() >= 2:
			_assert_eq("结绳先束缚自己", str(bind.effects[0].params.get("status_data").id), "bound")
			_assert_true("结绳自身 1 层", bool(bind.effects[0].params.get("self_target", false)))
			_assert_eq("结绳自身层数", str(bind.effects[0].params.get("stacks", 0)), "1")
			_assert_eq("结绳目标 2 层", str(bind.effects[1].params.get("stacks", 0)), "2")

	var cocoon = load("res://Data/EnemySkills/cocoon.tres")
	_assert_true("缩茧已生成", cocoon != null)
	if cocoon != null:
		_assert_eq("缩茧为对子", str(cocoon.pattern_type), str(PatternTypesScript.Type.PAIR))
		_assert_eq("缩茧目标自身", str(cocoon.target_type), str(EnemySkillScript.TargetType.SELF))
		_assert_eq("缩茧效果数", str(cocoon.effects.size()), "2")
		if cocoon.effects.size() >= 2:
			_assert_eq("缩茧先净化", str(cocoon.effects[0].effect_script_path), "res://Core/Effects/cleanse_effect.gd")
			_assert_eq("缩茧净化目标", str(cocoon.effects[0].params.get("target_scope", "")), "targets")
			_assert_eq("缩茧净化数量", str(cocoon.effects[0].params.get("amount", 0)), "1")
			_assert_eq("缩茧后加护甲", str(cocoon.effects[1].params.get("amount", 0)), "2")

	var spider = load("res://Data/EnemySkills/spider_silk_attack.tres")
	_assert_true("吐丝攻击已生成", spider != null)
	if spider != null:
		_assert_eq("吐丝攻击为单张", str(spider.pattern_type), str(PatternTypesScript.Type.SINGLE))
		_assert_eq("吐丝攻击花色数", str(spider.allowed_suits.size()), "2")
		_assert_eq("吐丝攻击效果数", str(spider.effects.size()), "2")
		if spider.effects.size() >= 2:
			_assert_eq("吐丝攻击先减护甲", str(spider.effects[0].effect_script_path), "res://Core/Effects/reduce_block_effect.gd")
			_assert_eq("吐丝攻击后挥砍", str(spider.effects[1].params.get("damage_type", "")), "slash")


func _test_enemy_assets() -> void:
	var paths := [
		"res://Data/Enemies/villager.tres",
		"res://Data/Enemies/deep_one.tres",
		"res://Data/Enemies/fanatic_priest.tres",
		"res://Data/Enemies/boss_tentacle.tres",
	]
	for path in paths:
		var data = load(path)
		_assert_true("加载敌人: %s" % path.get_file(), data != null)
		if data != null:
			_assert_true("%s 威势 1-10" % data.id, data.might >= 1 and data.might <= 10)
			_assert_true("%s 技能非空" % data.id, data.skills.size() > 0)


# =========================================================
# 断言辅助
# =========================================================
func _assert_eq(label: String, actual: Variant, expected: Variant) -> void:
	if str(actual) == str(expected):
		Log.d("  PASS %s" % label)
	else:
		_failures += 1
		Log.d("  FAIL %s: actual=%s expected=%s" % [label, str(actual), str(expected)])


func _assert_true(label: String, cond: bool) -> void:
	if cond:
		Log.d("  PASS %s" % label)
	else:
		_failures += 1
		Log.d("  FAIL %s (期望 true)" % label)
