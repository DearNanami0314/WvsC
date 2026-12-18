extends Node

const COLS := {
	"card_played": 2,
	"card_discarded": 2,
	"cards_drawn": 1,
	"damage_dealt": 2,
	"heal": 1,
	"block_added": 1,
	"skill_used": 1,
}

var failures := 0


class FakeTurn extends Node:
	var turn_number := 0


class FakeBattle extends Node:
	var player_controller: Node = null
	var turn_manager: Node = null


func _ready() -> void:
	var battle := FakeBattle.new()
	var player := Node.new()
	player.name = "PlayerController"
	var tm := FakeTurn.new()
	tm.turn_number = 2
	battle.player_controller = player
	battle.turn_manager = tm

	var log := BattleLog.new()
	battle.add_child(log)
	add_child(battle)
	await get_tree().process_frame

	log.begin_battle()
	log.begin_turn(2)

	var rec := {"n": 0}
	log.recorded.connect(func(_e): rec["n"] += 1)

	var c1 := _make_card("spade_a", CardData.Suit.SPADE, 1)
	var c2 := _make_card("heart_2", CardData.Suit.HEART, 2)

	Events.card_played.emit(c1)
	Events.card_played.emit(c2)
	Events.card_discarded.emit(c1, "discard_phase")
	Events.card_discarded.emit(c2, "played")
	Events.cards_drawn.emit(2)
	Events.damage_dealt.emit("PlayerController", "Enemy_0", 5, 3, "physical")
	Events.damage_dealt.emit("Enemy_0", "PlayerController", 4, 4, "physical")
	Events.heal_applied.emit(6, 4)
	Events.block_added.emit("PlayerController", 5)
	log.record_skill(null, PatternTypes.Type.PAIR, "元素调和", 6, [c1, c2], [])

	# --- 记录数量 ---
	_check("card_played", log.count_this_turn("card_played") == 2)
	_check("card_discarded", log.count_this_turn("card_discarded") == 2)
	_check("discard 排除 played", log.count_this_turn("card_discarded") - log.count_this_turn_where("card_discarded", "reason", "played") == 1)
	_check("cards_drawn 求和", log.sum_this_turn("cards_drawn", "count") == 2)
	_check("damage 求和", log.sum_this_turn("damage_dealt", "final_amount") == 7)
	_check("damage 受击", log.sum_this_turn_where("damage_dealt", "target", "PlayerController", "final_amount") == 4)
	_check("heal 求和", log.sum_this_turn("heal", "actual") == 4)
	_check("block 求和", log.sum_this_turn("block_added", "amount") == 5)
	_check("skill 计数", log.count_this_turn("skill_used") == 1)
	_check("player_name", log.player_name == "PlayerController")
	_check("last 记录", int(log.last_this_turn("skill_used").get("params", {}).get("card_count", 0)) == 2)
	_check("recorded 信号", int(rec["n"]) == 10)
	_check("has_this_turn", log.has_this_turn("skill_used") == true)

	# --- 维度查询 ---
	var q := BattleInfoQuery.new(log)
	_check("q.played_suit spade", q.played_suit("spade") == 1)
	_check("q.played_suit heart", q.played_suit("heart") == 1)
	_check("q.played_rank", q.played_rank(1) == 1)
	_check("q.played_card", q.played_card("spade_a") == 1)
	_check("q.discarded_suit 排除 played", q.discarded_suit("heart") == 0)
	_check("q.discarded_suit spade", q.discarded_suit("spade") == 1)
	_check("q.discarded_card", q.discarded_card("spade_a") == 1)
	_check("q.discarded_reason", q.discarded_reason("discard_phase") == 1)
	_check("q.damage_dealt_of_type", q.damage_dealt_of_type("physical") == 7)
	_check("q.damage_taken_of_type", q.damage_taken_of_type("physical") == 4)
	_check("q.damage_dealt_by", q.damage_dealt_by("PlayerController") == 3)
	_check("q.damage_taken_from", q.damage_taken_from("Enemy_0") == 4)
	_check("q.skill_used PAIR", q.skill_used("PAIR") == 1)
	_check("q.skill_named", q.skill_named("元素调和") == 1)

	# --- 回合隔离 ---
	log.begin_turn(3)
	_check("新回合清零", log.count_this_turn("card_played") == 0)
	_check("新回合 sum=0", log.sum_this_turn("damage_dealt", "final_amount") == 0)
	_check("新回合 last 为空", log.last_this_turn("skill_used").is_empty())

	# --- 非战斗状态不记录 ---
	log.end_battle()
	log.begin_turn(4)
	log.emit_event("card_played", {})
	_check("end_battle 后不记录", log.count_this_turn("card_played") == 0)

	if failures > 0:
		Log.d("[test_battle_log] FAIL: %d case(s) failed" % failures)
		get_tree().quit(1)
		return

	Log.d("[test_battle_log] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _make_card(id: String, suit: int, rank: int) -> CardData:
	var c := CardData.new()
	c.id = id
	c.suit = suit
	c.rank = rank
	return c


func _check(label: String, condition: bool) -> void:
	if condition:
		Log.d("  ✓ %s" % label)
		return
	failures += 1
	Log.d("  ✗ %s" % label)
	print("  FAIL " + label)
