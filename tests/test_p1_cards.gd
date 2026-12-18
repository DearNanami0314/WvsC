extends Node

# =========================================================
# Demo 1.7 P1 卡牌数据回归测试
# 覆盖：
#   - 梅林 starting_deck = 52（40 普通 + 12 旧 JQK）
#   - 旧存档 id "0_1" → "spades_a" 兼容
#   - 7 张新增特殊牌存在、类型/稀有度正确
#   - ♥K 血契的条件嵌套结构
#   - 旧钩子已改为 passive_bonus（♠J/♥J/♥Q/♦J）
#   - battle_start_only：♥J 回春 / ♦J 铁壁只在战斗开始执行
# =========================================================

const ShopPricingScript := preload("res://Core/Shop/shop_pricing.gd")

var _failures := 0


func _ready() -> void:
	Log.d("[test_p1_cards] ====== START ======")
	_failures = 0

	var merlin: CharacterData = load("res://Data/merlin.tres") as CharacterData
	_assert_true("merlin 可加载", merlin != null)
	if merlin == null:
		_finish()
		return

	# ---------- 1. starting_deck ----------
	_assert_eq("starting_deck 数量", str(merlin.starting_deck.size()), "52")
	var deck: Array = DeckFactory.build_character_deck(merlin)
	_assert_eq("构建牌组数量", str(deck.size()), "52")
	var normals := 0
	var specials := 0
	for c in deck:
		if c.card_type == CardData.CardType.NORMAL:
			normals += 1
		else:
			specials += 1
	_assert_eq("普通牌数量", str(normals), "40")
	_assert_eq("特殊牌数量", str(specials), "12")

	# 新卡不应在初始牌组
	var new_ids := [
		"hearts_j_renew", "diamonds_j_bulwark", "diamonds_q_focus",
		"spades_k_venomfang", "hearts_k_bloodpact", "diamonds_k_foresight",
		"clubs_k_breaker",
	]
	for id in new_ids:
		_assert_true("初始牌组不含新卡 %s" % id, not _deck_has_id(deck, id))

	# ---------- 2. 旧 id 兼容 ----------
	var legacy_a := DeckFactory.get_card_by_id("0_1")
	_assert_true("旧 id 0_1 → spades_a", legacy_a != null and legacy_a.id == "spades_a")
	var legacy_10 := DeckFactory.get_card_by_id("3_10")
	_assert_true("旧 id 3_10 → diamonds_10", legacy_10 != null and legacy_10.id == "diamonds_10")

	# ---------- 3. 7 张新卡 ----------
	var expected := {
		"hearts_j_renew": [CardData.CardType.PASSIVE_HOLD, CardData.Rarity.UNCOMMON],
		"diamonds_j_bulwark": [CardData.CardType.PASSIVE_HOLD, CardData.Rarity.COMMON],
		"diamonds_q_focus": [CardData.CardType.PASSIVE_TRIGGER, CardData.Rarity.UNCOMMON],
		"spades_k_venomfang": [CardData.CardType.ACTIVE, CardData.Rarity.RARE],
		"hearts_k_bloodpact": [CardData.CardType.ACTIVE, CardData.Rarity.RARE],
		"diamonds_k_foresight": [CardData.CardType.ACTIVE, CardData.Rarity.UNCOMMON],
		"clubs_k_breaker": [CardData.CardType.ACTIVE, CardData.Rarity.UNCOMMON],
	}
	for id in expected.keys():
		var c = DeckFactory.get_card_by_id(str(id))
		_assert_true("新卡存在 %s" % id, c != null)
		if c == null:
			continue
		_assert_eq("%s 类型" % id, str(c.card_type), str(expected[id][0]))
		_assert_eq("%s 稀有度" % id, str(c.rarity), str(expected[id][1]))
		_assert_true("%s 有 special" % id, c.special != null)

	# ---------- 4. ♥K 血契条件嵌套 ----------
	var blood = DeckFactory.get_card_by_id("hearts_k_bloodpact")
	if blood != null and blood.special != null and blood.special.active_sequence != null:
		var acts: Array = blood.special.active_sequence.effects
		_assert_eq("血契 active 效果数", str(acts.size()), "1")
		var cond = acts[0]
		_assert_true("血契首效果是 conditional",
			str(cond.effect_script_path).ends_with("conditional_effect.gd"))
		var p: Dictionary = cond.params
		_assert_true("血契条件含手牌",
			str(p.get("condition", "")).contains("info.hand_size"))
		_assert_true("血契 if_true 有 1 个效果",
			(p.get("if_true_effects", []) as Array).size() == 1)
		_assert_true("血契 if_false 有 2 个效果",
			(p.get("if_false_effects", []) as Array).size() == 2)
	else:
		_assert_true("血契结构可读", false)

	# ---------- 5. 旧钩子已改为 passive_bonus ----------
	_assert_eq("♠J passive bonus_damage",
		str(_first_hold_param("spades_j", "bonus_damage")), "1")
	_assert_eq("♥J passive bonus_heal",
		str(_first_hold_param("hearts_j", "bonus_heal")), "1")
	_assert_eq("♥Q passive bonus_heal",
		str(_first_hold_param("hearts_q", "bonus_heal")), "1")
	_assert_eq("♦J passive discard_retain",
		str(_first_hold_param("diamonds_j", "discard_retain")), "1")

	# ---------- 6. 运行时被动加成 + battle_start_only ----------
	await _test_runtime_hold()

	# ---------- 7. CardUI 同花色点数名字区分 ----------
	await _test_card_ui()

	# ---------- 8. 稀有度价格区间 ----------
	_test_pricing()

	_finish()


func _test_runtime_hold() -> void:
	var scene = load("res://Battle/battle.tscn")
	_assert_true("battle.tscn 可加载", scene != null)
	if scene == null:
		return
	var battle = scene.instantiate()
	add_child(battle)
	await get_tree().process_frame
	await get_tree().process_frame

	var pc = battle.get_node_or_null("PlayerController")
	var cs = battle.character_stats
	_assert_true("PlayerController 存在", pc != null)
	_assert_true("character_stats 存在", cs != null)
	if pc == null or cs == null:
		return

	# 旧卡被动加成（♠J +1 dmg；♥J+♥Q 各 +1 heal；♦J +1 retain）
	_assert_eq("运行时 bonus_damage", str(cs.bonus_damage), "1")
	_assert_eq("运行时 bonus_heal", str(cs.bonus_heal), "2")
	_assert_eq("运行时 passive_discard_retain", str(cs.passive_discard_retain), "1")

	var dm = pc.deck_manager
	var block_comp = pc.get_node_or_null("BlockComponent")

	# 注入新卡到生效牌库
	var renew = CardInstance.from_template(DeckFactory.get_card_by_id("hearts_j_renew"))
	var bulwark = CardInstance.from_template(DeckFactory.get_card_by_id("diamonds_j_bulwark"))
	_assert_true("回春可实例化", renew != null)
	_assert_true("铁壁可实例化", bulwark != null)
	if renew == null or bulwark == null:
		return
	dm.draw_pile.append(renew)
	dm.draw_pile.append(bulwark)

	# 准备 5 张弃牌，供回春回收
	for i in range(5):
		if dm.draw_pile.is_empty():
			break
		dm.discard_pile.append(dm.draw_pile.pop_front())

	var discard_before: int = dm.discard_pile.size()
	var block_before: int = block_comp.current_block if block_comp != null else 0
	# 回春 heal 2 会叠加牌库里的被动治疗加成（♥J / ♥Q 各 +1）
	var heal_bonus := 0
	for c in dm.draw_pile:
		if c is CardData and (c.id == "hearts_j" or c.id == "hearts_q"):
			heal_bonus += 1
	for c in dm.discard_pile:
		if c is CardData and (c.id == "hearts_j" or c.id == "hearts_q"):
			heal_bonus += 1
	var expected_heal: int = mini(2 + heal_bonus, discard_before)

	await battle.refresh_hold_effects(true)
	_assert_eq("战斗开始：回春回收 2+被动张", str(dm.discard_pile.size()), str(discard_before - expected_heal))
	_assert_eq("战斗开始：铁壁 +2 护甲",
		str(block_comp.current_block if block_comp != null else 0), str(block_before + 2))

	var discard_after: int = dm.discard_pile.size()
	var block_after: int = block_comp.current_block if block_comp != null else 0

	await battle.refresh_hold_effects(false)
	_assert_eq("刷新阶段：回春不重复回收", str(dm.discard_pile.size()), str(discard_after))
	_assert_eq("刷新阶段：铁壁不重复加护甲",
		str(block_comp.current_block if block_comp != null else 0), str(block_after))


func _test_card_ui() -> void:
	var scene = load("res://Scenes/CardUI/card_ui.tscn")
	if scene == null:
		_assert_true("CardUI 可加载", false)
		return
	var ui = scene.instantiate()
	add_child(ui)
	await get_tree().process_frame

	ui.card_data = DeckFactory.get_card_by_id("spades_k_venomfang")
	await get_tree().process_frame
	var name_label = ui.get_node_or_null("Panel/VBox/Name")
	_assert_true("CardUI Name 节点存在", name_label != null)
	if name_label != null:
		_assert_true("新卡显示小号名字", name_label.visible and name_label.text == "毒牙")

	ui.card_data = DeckFactory.get_card_by_id("spades_k")
	await get_tree().process_frame
	if name_label != null:
		_assert_true("旧卡隐藏小号名字", not name_label.visible)


func _test_pricing() -> void:
	var rarities := [
		CardData.Rarity.COMMON,
		CardData.Rarity.UNCOMMON,
		CardData.Rarity.RARE,
		CardData.Rarity.LEGENDARY,
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	for r in rarities:
		var pr: Vector2i = ShopPricingScript.price_range(r)
		var ok := true
		for _i in range(30):
			var p: int = ShopPricingScript.roll_price(r, rng)
			if p < pr.x or p > pr.y:
				ok = false
				break
		_assert_true("稀有度 %d 价格落在 %d~%d" % [r, pr.x, pr.y], ok)


func _first_hold_param(card_id: String, key: String) -> Variant:
	var c = DeckFactory.get_card_by_id(card_id)
	if c == null or c.special == null or c.special.hold_sequence == null:
		return null
	var effs: Array = c.special.hold_sequence.effects
	if effs.is_empty():
		return null
	return effs[0].params.get(key, null)


func _deck_has_id(deck: Array, card_id: String) -> bool:
	for c in deck:
		if c is CardData and c.id == card_id:
			return true
	return false


func _finish() -> void:
	Log.d("[test_p1_cards] ====== END ======")
	if _failures > 0:
		Log.d("[test_p1_cards] FAIL: %d cases" % _failures)
		get_tree().quit(1)
	else:
		Log.d("[test_p1_cards] ALL PASS")
		preload("res://Core/Debug/headless_exit.gd").success()


func _assert_eq(label: String, actual: Variant, expected: Variant) -> void:
	if str(actual) == str(expected):
		Log.d("  PASS %s" % label)
		return
	_failures += 1
	Log.d("  FAIL %s: actual=%s expected=%s" % [label, str(actual), str(expected)])


func _assert_true(label: String, cond: bool) -> void:
	if cond:
		Log.d("  PASS %s" % label)
		return
	_failures += 1
	Log.d("  FAIL %s (期望 true)" % label)
