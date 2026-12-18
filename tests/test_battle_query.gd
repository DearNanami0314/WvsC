extends Node

const ENEMY_LIFE_SCRIPT := preload("res://Core/Components/enemy_life_component.gd")
const STATUS_DATA_SCRIPT := preload("res://CustomResources/status_data.gd")
const STATUS_SCRIPT := preload("res://Core/Status/status.gd")

var failures := 0


class FakeBattle extends Node:
	var list: Array = []
	var turn_manager: Node = null
	var battle_log: Node = null

	func get_enemy_controllers() -> Array:
		return list


class FakeTurn extends Node:
	var turn_number := 0


class FakeHand extends Node:
	var count := 0

	func get_card_count() -> int:
		return count


class FakeDeck extends Node:
	var draw_pile: Array = []
	var discard_pile: Array = []
	var destroyed_pile: Array = []


class FakeStats extends Node:
	var gold := 0

	func get_total_cards() -> int:
		return 12


class FakeEnemyCtrl extends Node:
	var data: EnemyData

	func get_enemy_data() -> EnemyData:
		return data


func _ready() -> void:
	var enemy1 := _make_entity(30, 30, 4, {"poison": 3})
	var enemy2 := _make_entity(12, 20, 0, {})
	var dead := _make_entity(0, 15, 0, {})

	# --- 基础读取 ---
	_check("hp", BattleQuery.hp(enemy1) == 30)
	_check("max_hp", BattleQuery.max_hp_of(enemy1) == 30)
	_check("block", BattleQuery.block(enemy1) == 4)
	_check("stacks", BattleQuery.stacks(enemy1, "poison") == 3)
	_check("stacks 缺失=0", BattleQuery.stacks(enemy1, "burn") == 0)
	_check("is_dead", BattleQuery.is_dead(dead) == true)
	_check("is_dead 存活", BattleQuery.is_dead(enemy1) == false)
	_check("null 节点 hp=0", BattleQuery.hp(null) == 0)
	_check("null 节点 视为死亡", BattleQuery.is_dead(null) == true)

	# --- 组装 context ---
	var battle := FakeBattle.new()
	battle.list = [enemy1, enemy2, dead]
	var turn := FakeTurn.new()
	turn.turn_number = 3
	battle.turn_manager = turn

	var hand := FakeHand.new()
	hand.count = 4
	var deck := FakeDeck.new()
	deck.draw_pile = [1, 2, 3]
	deck.discard_pile = [1, 2]

	var stats := FakeStats.new()
	stats.gold = 25

	var player := _make_entity(40, 60, 0, {})
	battle.add_child(player)

	var ctx := {
		"targets": [enemy1],
		"source_node": player,
		"battle_controller": battle,
		"hand_manager": hand,
		"deck_manager": deck,
		"character_stats": stats,
		"repeat_count": 2,
	}

	# 结构化记录（回合内回溯）
	var log := BattleLog.new()
	battle.add_child(log)
	battle.battle_log = log
	log.begin_battle()
	log.player_name = "Entity"
	log.begin_turn(3)
	log.emit_event("card_played", {"card_id": "x"})
	log.emit_event("damage_dealt", {"target": "Entity", "final_amount": 4})
	log.emit_event("damage_dealt", {"target": "Enemy_0", "final_amount": 6})

	var info := BattleQuery.snapshot(ctx)
	_check("info.target_hp", int(info["target_hp"]) == 30)
	_check("info.caster_hp", int(info["caster_hp"]) == 40)
	_check("info.caster_max_hp", int(info["caster_max_hp"]) == 60)
	_check("info.target_dead", bool(info["target_dead"]) == false)
	_check("info.enemy_count 排除死亡", int(info["enemy_count"]) == 2)
	_check("info.lowest_enemy_hp", int(info["lowest_enemy_hp"]) == 12)
	_check("info.highest_enemy_hp", int(info["highest_enemy_hp"]) == 30)
	_check("info.hand_size", int(info["hand_size"]) == 4)
	_check("info.draw_pile_size", int(info["draw_pile_size"]) == 3)
	_check("info.discard_pile_size", int(info["discard_pile_size"]) == 2)
	_check("info.deck_total", int(info["deck_total"]) == 12)
	_check("info.gold", int(info["gold"]) == 25)
	_check("info.turn_number", int(info["turn_number"]) == 3)
	_check("info.repeat_count", int(info["repeat_count"]) == 2)
	_check("info.target_poison", int(info["target_poison"]) == 3)
	_check("info 缺失状态=0", int(info["target_vulnerable"]) == 0)
	_check("info.cards_played_this_turn", int(info["cards_played_this_turn"]) == 1)
	_check("info.damage_dealt_this_turn", int(info["damage_dealt_this_turn"]) == 10)
	_check("info.damage_taken_this_turn", int(info["damage_taken_this_turn"]) == 4)

	# --- 事实键完整性（防止文档/表达式引用到不存在的键）---
	for key in BattleQuery.FACTS:
		_check("FACTS 存在: " + key, info.has(key))
	for sid in BattleQuery.FLAT_STATUSES:
		_check("target_" + sid, info.has("target_" + sid))
		_check("caster_" + sid, info.has("caster_" + sid))

	# --- 条件表达式：旧变量兼容 ---
	_check("旧条件 target_hp <= 10", bool(ConditionEvaluator.evaluate("target_hp <= 10", ctx)["value"]) == false)
	_check("旧条件 target_hp <= 30", bool(ConditionEvaluator.evaluate("target_hp <= 30", ctx)["value"]) == true)
	_check("旧条件 target_dead", bool(ConditionEvaluator.evaluate("target_dead", ctx)["value"]) == false)

	# --- 条件表达式：info ---
	_check("info.enemy_count >= 2", bool(ConditionEvaluator.evaluate("info.enemy_count >= 2", ctx)["value"]) == true)
	_check("info.target_poison >= 3 and info.hand_size >= 1",
		bool(ConditionEvaluator.evaluate("info.target_poison >= 3 and info.hand_size >= 1", ctx)["value"]) == true)
	_check("info 比例计算",
		bool(ConditionEvaluator.evaluate("info.caster_hp * 3 <= info.caster_max_hp * 2", ctx)["value"]) == true)
	_check("info 下标访问",
		bool(ConditionEvaluator.evaluate("info[\"hand_size\"] == 4", ctx)["value"]) == true)

	# --- 表达式写错必须被识别（不能静默变成 true）---
	var bad := ConditionEvaluator.evaluate("info.target_hpp > 0", ctx)
	_check("拼错 key 不返回 true", bool(bad["value"]) == false)

	# --- enemy_nodes fallback：context 无 battle_controller 时向上找 ---
	var ctx2 := ctx.duplicate()
	ctx2.erase("battle_controller")
	_check("fallback 找到 battle", BattleQuery.enemy_nodes(ctx2).size() == 3)
	_check("fallback turn_number", int(BattleQuery.turn_number(ctx2)) == 3)

	# --- 同类型存活怪物数量 ---
	var same1 := _make_ctrl("beast", 5)
	var same2 := _make_ctrl("beast", 5)
	var same_dead := _make_ctrl("beast", 0)
	var other := _make_ctrl("humanoid", 5)
	var same_battle := FakeBattle.new()
	same_battle.list = [same1, same2, same_dead, other]
	var same_ctx := {
		"enemy_controller": same1,
		"source_node": same1,
		"battle_controller": same_battle,
	}
	_check("same_type_enemy_count 含自身且排除死亡/异类",
		BattleQuery.same_type_enemy_count(same_ctx) == 2)
	_check("same_type_enemy_count 表达式",
		int(ConditionEvaluator.evaluate_value("info.same_type_enemy_count", same_ctx)["value"]) == 2)
	_check("same_type_enemy_count 无自身类型=0",
		BattleQuery.same_type_enemy_count({"battle_controller": same_battle}) == 0)

	# --- 导入期校验 ---
	_check("validate 旧条件", bool(ConditionEvaluator.validate("target_hp <= 10")["ok"]) == true)
	_check("validate info 条件", bool(ConditionEvaluator.validate("info.enemy_count >= 2")["ok"]) == true)
	_check("validate 状态字段", bool(ConditionEvaluator.validate("info.target_poison >= 3")["ok"]) == true)
	_check("validate 空条件", bool(ConditionEvaluator.validate("")["ok"]) == true)
	_check("validate 语法错误", bool(ConditionEvaluator.validate("target_hp <=")["ok"]) == false)
	_check("validate 未知 info 字段", bool(ConditionEvaluator.validate("info.target_hpp > 0")["ok"]) == false)
	_check("validate 未知变量", bool(ConditionEvaluator.validate("targethp > 0")["ok"]) == false)
	_check("CsvSchema 参数校验通过", CsvSchema.validate_param("condition", "info.hand_size >= 1") == "")
	_check("CsvSchema 参数校验失败", CsvSchema.validate_param("condition", "info.nope > 0") != "")
	_check("CsvSchema 非 condition 不校验", CsvSchema.validate_param("amount", "abc") == "")
	_check("CsvSchema stop_condition 校验通过", CsvSchema.validate_param("stop_condition", "info.cards_played_this_turn < 3") == "")
	_check("CsvSchema stop_condition 校验失败", CsvSchema.validate_param("stop_condition", "info.nope > 0") != "")

	# --- 维度查询（q）---
	_check("q.played_card 条件", bool(ConditionEvaluator.evaluate("q.played_card(\"x\") >= 1", ctx)["value"]) == true)
	_check("q.damage_taken_of_type 条件", bool(ConditionEvaluator.evaluate("q.damage_taken_of_type(\"physical\") == 4", ctx)["value"]) == true)
	_check("validate q 方法", bool(ConditionEvaluator.validate("q.played_suit(\"spade\") >= 1")["ok"]) == true)
	_check("validate q 未知方法", bool(ConditionEvaluator.validate("q.nope()")["ok"]) == false)
	_check("validate q 未知花色", bool(ConditionEvaluator.validate("q.played_suit(\"spad\") > 0")["ok"]) == false)
	_check("validate q 未知伤害类型", bool(ConditionEvaluator.validate("q.damage_dealt_of_type(\"fire\") > 0")["ok"]) == false)

	if failures > 0:
		Log.d("[test_battle_query] FAIL: %d case(s) failed" % failures)
		get_tree().quit(1)
		return

	Log.d("[test_battle_query] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


# =========================================================
# 辅助
# =========================================================

func _make_ctrl(enemy_type: String, hp_value: int) -> Node:
	var ctrl := FakeEnemyCtrl.new()
	ctrl.data = EnemyData.new()
	ctrl.data.type = enemy_type
	var life = ENEMY_LIFE_SCRIPT.new()
	life.name = "LifeComponent"
	life.max_hp = 10
	life.current_hp = hp_value
	ctrl.add_child(life)
	return ctrl


func _make_entity(hp_value: int, max_value: int, block_value: int, statuses: Dictionary) -> Node:
	var root := Node.new()
	root.name = "Entity"

	var life = ENEMY_LIFE_SCRIPT.new()
	life.name = "LifeComponent"
	life.max_hp = max_value
	life.current_hp = hp_value
	root.add_child(life)

	var blk := BlockComponent.new()
	blk.name = "BlockComponent"
	blk.current_block = block_value
	root.add_child(blk)

	var sc := StatusComponent.new()
	sc.name = "StatusComponent"
	root.add_child(sc)
	for sid in statuses:
		var sd = STATUS_DATA_SCRIPT.new()
		sd.id = sid
		sd.max_stacks = 99
		var st = STATUS_SCRIPT.new()
		st.data = sd
		st.current_stacks = int(statuses[sid])
		sc._statuses.append(st)

	return root


func _check(label: String, condition: bool) -> void:
	if condition:
		Log.d("  ✓ %s" % label)
		return
	failures += 1
	Log.d("  ✗ %s" % label)
	print("  FAIL " + label)
