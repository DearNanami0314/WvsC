extends Node

const ENEMY_LIFE_SCRIPT := preload("res://Core/Components/enemy_life_component.gd")

var failures := 0


class FakeBattle extends Node:
	var list: Array = []
	var battle_log: Node = null

	func get_enemy_controllers() -> Array:
		return list


class FakeEnemy extends Node:
	var planned_size := 0
	var discarded := 0
	var refilled := 0

	func get_planned_hand_size() -> int:
		return planned_size

	func discard_planned(count: int, _random: bool = false) -> int:
		var n := mini(count, planned_size)
		planned_size -= n
		discarded += n
		return n

	func refill_planned(count: int) -> int:
		planned_size += count
		refilled += count
		return count


class FakeHand extends Node:
	var cards: Array = []

	func get_card_count() -> int:
		return cards.size()

	func get_cards() -> Array:
		return cards.duplicate()

	func remove_card(c) -> void:
		cards.erase(c)


class FakeDeck extends Node:
	var draw_pile: Array = []
	var discard_pile: Array = []

	func discard_card(c, _reason: String = "") -> void:
		discard_pile.append(c)


class FakePc extends Node:
	var hand_manager: Node = null
	var deck_manager: Node = null

	func draw_cards(n: int) -> void:
		for _i in range(n):
			hand_manager.cards.append(999)


func _ready() -> void:
	var stack := EffectStack.new()
	var source := _make_entity("Source", 20)
	var e1 := _make_entity("Entity", 30, FakeEnemy.new())
	var e2 := _make_entity("Entity2", 25)

	var battle := FakeBattle.new()
	battle.list = [e1, e2]
	var hand := FakeHand.new()
	hand.cards = [1, 2, 3]
	var deck := FakeDeck.new()
	deck.draw_pile = [1, 2, 3]
	var pc := FakePc.new()
	pc.hand_manager = hand
	pc.deck_manager = deck

	var ctx := {
		"targets": [e1],
		"source_node": source,
		"battle_controller": battle,
		"hand_manager": hand,
		"deck_manager": deck,
		"player_controller": pc,
		"effect_stack": stack,
	}

	# --- 目标解析：self ---
	var block_self := BlockEffect.new()
	block_self.setup({"amount": 3, "target": "self"})
	block_self.execute(ctx)
	_check("target=self 给施法者护甲", _block_of(source) == 3)

	# --- 目标解析：all_enemies ---
	var block_all := BlockEffect.new()
	block_all.setup({"amount": 2, "target": "all_enemies"})
	block_all.execute(ctx)
	_check("target=all_enemies 给全体敌人护甲", _block_of(e1) == 2 and _block_of(e2) == 2)

	# --- 动态参数 + 状态翻倍 ---
	var poison: StatusData = load("res://Data/Statuses/poison.tres")
	var apply1 := ApplyStatusEffect.new()
	apply1.setup({"status_data": poison, "stacks": 3})
	apply1.execute(ctx)
	_check("初始中毒 3 层", _stacks_of(e1, "poison") == 3)

	var apply2 := ApplyStatusEffect.new()
	apply2.setup({
		"status_data": poison,
		"stacks_expr": "info.target_poison",
		"force_stack": true,
		"ignore_max_stacks": true,
	})
	apply2.execute(ctx)
	_check("stacks_expr 翻倍 → 6 层", _stacks_of(e1, "poison") == 6)

	# --- 弃牌随机 + 手牌兜底（context 里没有 hand_manager） ---
	var ctx_no_hand := ctx.duplicate()
	ctx_no_hand.erase("hand_manager")
	var discard := DiscardEffect.new()
	discard.setup({"amount": 1, "random": true})
	discard.execute(ctx_no_hand)
	_check("random 弃牌 1 张（兜底找到 hand_manager）", hand.get_card_count() == 2 and deck.discard_pile.size() == 1)

	# --- 目标威势数 ---
	e1.planned_size = 4
	_check("target_might_count", BattleQuery.target_might_count(ctx) == 4)

	# --- 上回合查询 ---
	var log := BattleLog.new()
	battle.battle_log = log
	log.begin_battle()
	log.player_name = "Player"
	log.begin_turn(2)
	log.emit_event("damage_dealt", {"source": "Entity", "target": "Player", "final_amount": 5})
	log.emit_event("turn_ended", {"draw_pile_size": 10})
	log.begin_turn(3)

	_check("按回合查询", log.sum_turn_where(2, "damage_dealt", "source", "Entity", "final_amount") == 5)
	_check("上回合来自目标伤害", BattleInfoQuery.new(log, "Entity").damage_taken_from_previous_turn() == 5)

	var info := BattleQuery.snapshot(ctx)
	_check("上回合末抽牌堆", int(info["draw_pile_size_last_turn_end"]) == 10)
	_check("抽牌堆差额", int(info["draw_pile_gap_last_turn"]) == 7)

	# --- set_var + vars ---
	var setv := SetVarEffect.new()
	setv.setup({"name": "x", "expr": "3 + 4"})
	setv.execute(ctx)
	_check("set_var 写入 vars", int(ctx.get("vars", {}).get("x", -1)) == 7)
	_check("条件可读 vars", bool(ConditionEvaluator.evaluate("vars.x == 7", ctx)["value"]) == true)

	# --- 胜者通吃：组合效果（set_var + conditional + discard/draw/enemy_*）---
	var skill: Skill = load("res://Data/Skills/winner_takes_all.tres")
	_check("胜者通吃技能可加载", skill != null)

	# 情形 A：手牌 3 > 威势 1 → 双方都弃，玩家补 3
	hand.cards = [1, 2, 3]
	e1.planned_size = 1
	e1.discarded = 0
	e1.refilled = 0
	ctx.erase("vars")
	var effects: Array = skill.create_effects()
	for i in range(effects.size() - 1, -1, -1):
		stack.push(effects[i], ctx)
	await stack.resolve_all()
	_check("胜者通吃 A：手牌弃 3 摸 3", hand.get_card_count() == 3)
	_check("胜者通吃 A：敌方弃 1 未补", e1.discarded == 1 and e1.refilled == 0 and e1.planned_size == 0)

	# 情形 B：手牌 1 < 威势 3 → 敌方弃 3 补 3
	hand.cards = [1]
	e1.planned_size = 3
	e1.discarded = 0
	e1.refilled = 0
	ctx.erase("vars")
	var effects2: Array = skill.create_effects()
	for i in range(effects2.size() - 1, -1, -1):
		stack.push(effects2[i], ctx)
	await stack.resolve_all()
	_check("胜者通吃 B：手牌清空", hand.get_card_count() == 0)
	_check("胜者通吃 B：敌方弃 3 补 3", e1.discarded == 3 and e1.refilled == 3 and e1.planned_size == 3)

	if failures > 0:
		Log.d("[test_skill_params] FAIL: %d case(s) failed" % failures)
		get_tree().quit(1)
		return

	Log.d("[test_skill_params] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _make_entity(node_name: String, hp_value: int, root: Node = null) -> Node:
	if root == null:
		root = Node.new()
	root.name = node_name

	var life = ENEMY_LIFE_SCRIPT.new()
	life.name = "LifeComponent"
	life.max_hp = hp_value
	life.current_hp = hp_value
	root.add_child(life)

	var blk := BlockComponent.new()
	blk.name = "BlockComponent"
	root.add_child(blk)

	var sc := StatusComponent.new()
	sc.name = "StatusComponent"
	root.add_child(sc)
	return root


func _block_of(node) -> int:
	var b = node.get_node_or_null("BlockComponent")
	return int(b.current_block) if b != null else 0


func _stacks_of(node, status_id: String) -> int:
	var sc = node.get_node_or_null("StatusComponent")
	return int(sc.get_status_stacks(status_id)) if sc != null else 0


func _check(label: String, condition: bool) -> void:
	if condition:
		Log.d("  ✓ %s" % label)
		return
	failures += 1
	Log.d("  ✗ %s" % label)
	print("  FAIL " + label)
