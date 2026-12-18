extends Node

# =========================================================
# Demo 1.7.2 变牌系统回归测试
# 覆盖：
#   - 改花色 / 改点数 / 点数循环 / 特殊能力保留
#   - BECOME 整张替换、到期恢复、清空旧变化
#   - 叠加变化与部分过期
#   - UNTIL_DISCARD / END_OF_BATTLE / UNTIL_REST / PERMANENT
#   - 存档 / 读档
#   - transform_card 效果（top / all / choose / become / suit=choose）
#   - 变牌后牌型识别
# =========================================================

const CardTransformScript := preload("res://Core/Cards/card_transform.gd")
const CardTransformServiceScript := preload("res://Core/Cards/card_transform_service.gd")
const TransformCardEffectScript := preload("res://Core/Effects/transform_card_effect.gd")
const SkillLibraryScript := preload("res://Core/Skills/skill_registry.gd")

var _failures := 0


class FakeDeck extends Node:
	var draw_pile: Array = []
	var discard_pile: Array = []

	func discard_card(card, _reason: String = "") -> void:
		discard_pile.append(card)


class FakeHand extends Node:
	var cards: Array = []

	func get_cards() -> Array:
		return cards.duplicate()


class FakePc extends Node:
	var hand_manager: Node = null
	var deck_manager: Node = null


class FakeEnemyController extends Node:
	var cards: Array = []
	var replanned := 0

	func get_planned_hand() -> Array:
		return cards.duplicate()

	func replan() -> void:
		replanned += 1


func _ready() -> void:
	Log.d("[test_card_transform] ====== START ======")
	_failures = 0

	_test_basic_identity()
	_test_rank_wrap()
	_test_become()
	_test_stacking()
	_test_durations()
	_test_save_load()
	_test_joker_rejection()
	await _test_effect()
	await _test_copy_rank()
	await _test_enemy_transform()
	_test_content()
	_test_new_content()
	_test_pattern()
	await _test_card_ui()

	_finish()


# =========================================================
# 基础身份
# =========================================================

func _test_basic_identity() -> void:
	var base = DeckFactory.get_card_by_id("spades_5")
	var card = CardInstance.from_template(base)
	_assert_eq("初始花色", str(card.suit), str(CardData.Suit.SPADE))
	_assert_eq("初始短名", card.get_short_text(), "♠5")

	var t = CardTransformScript.make_set_suit(CardData.Suit.HEART, CardTransformScript.Duration.UNTIL_REST)
	_assert_true("改花色成功", CardTransformServiceScript.apply(card, t))
	_assert_eq("改花色后 suit", str(card.suit), str(CardData.Suit.HEART))
	_assert_eq("改花色后短名", card.get_short_text(), "♥5")
	_assert_eq("改花色后 id 保持 base", card.id, "spades_5")
	_assert_true("被标记为已变化", card.is_transformed())

	# 特殊牌改点数：能力保留
	var special_base = DeckFactory.get_card_by_id("spades_k")
	var special = CardInstance.from_template(special_base)
	var t2 = CardTransformScript.make_set_rank(5, CardTransformScript.Duration.END_OF_BATTLE)
	CardTransformServiceScript.apply(special, t2)
	_assert_eq("特殊牌改点数后短名", special.get_short_text(), "♠5")
	_assert_true("特殊能力保留", special.special != null)
	_assert_eq("特殊牌 display_name 跟随短名", special.display_name, "♠5")


# =========================================================
# 点数循环
# =========================================================

func _test_rank_wrap() -> void:
	var k = CardInstance.from_template(DeckFactory.get_card_by_id("spades_k"))
	CardTransformServiceScript.apply(
		k, CardTransformScript.make_rank_delta(1, CardTransformScript.Duration.PERMANENT)
	)
	_assert_eq("K+1 = A", str(k.rank), "1")

	var a = CardInstance.from_template(DeckFactory.get_card_by_id("spades_a"))
	CardTransformServiceScript.apply(
		a, CardTransformScript.make_rank_delta(-1, CardTransformScript.Duration.PERMANENT)
	)
	_assert_eq("A-1 = K", str(a.rank), "13")

	var ten = CardInstance.from_template(DeckFactory.get_card_by_id("spades_10"))
	CardTransformServiceScript.apply(
		ten, CardTransformScript.make_rank_delta(5, CardTransformScript.Duration.PERMANENT)
	)
	_assert_eq("10+5 = 2", str(ten.rank), "2")


# =========================================================
# BECOME
# =========================================================

func _test_become() -> void:
	var card = CardInstance.from_template(DeckFactory.get_card_by_id("spades_5"))
	var t = CardTransformScript.make_become(
		"spades_k_venomfang", CardTransformScript.Duration.UNTIL_DISCARD
	)
	_assert_true("BECOME 成功", CardTransformServiceScript.apply(card, t))
	_assert_eq("BECOME 后 id", card.id, "spades_k_venomfang")
	_assert_true("BECOME 后获得特殊能力", card.special != null)
	_assert_eq("BECOME 后 card_type", str(card.card_type), str(CardData.CardType.ACTIVE))
	_assert_eq("BECOME 后 display_name", card.display_name, "毒牙")

	CardTransformServiceScript.expire_card(card, CardTransformScript.Duration.UNTIL_DISCARD)
	_assert_eq("BECOME 到期后 id", card.id, "spades_5")
	_assert_true("BECOME 到期后无特殊能力", card.special == null)
	_assert_eq("BECOME 到期后短名", card.get_short_text(), "♠5")

	# BECOME 会清空之前的变化
	var card2 = CardInstance.from_template(DeckFactory.get_card_by_id("spades_5"))
	CardTransformServiceScript.apply(
		card2,
		CardTransformScript.make_set_suit(CardData.Suit.HEART, CardTransformScript.Duration.PERMANENT)
	)
	CardTransformServiceScript.apply(
		card2,
		CardTransformScript.make_become("clubs_5", CardTransformScript.Duration.UNTIL_REST)
	)
	_assert_eq("BECOME 后变化数", str(card2.transforms.size()), "1")
	CardTransformServiceScript.expire_card(card2, CardTransformScript.Duration.UNTIL_REST)
	_assert_eq("BECOME 到期后回到 base（旧变化已清空）",
		card2.get_short_text(), "♠5")


# =========================================================
# 叠加 / 部分过期
# =========================================================

func _test_stacking() -> void:
	var card = CardInstance.from_template(DeckFactory.get_card_by_id("spades_5"))
	CardTransformServiceScript.apply(
		card,
		CardTransformScript.make_set_suit(CardData.Suit.HEART, CardTransformScript.Duration.UNTIL_REST)
	)
	CardTransformServiceScript.apply(
		card,
		CardTransformScript.make_rank_delta(2, CardTransformScript.Duration.UNTIL_DISCARD)
	)
	_assert_eq("叠加后短名", card.get_short_text(), "♥7")

	CardTransformServiceScript.expire_card(card, CardTransformScript.Duration.UNTIL_DISCARD)
	_assert_eq("只撤掉点数变化", card.get_short_text(), "♥5")


# =========================================================
# 过期时机
# =========================================================

func _test_durations() -> void:
	# 进入弃牌堆
	var dm := DeckManager.new()
	add_child(dm)
	var c1 = CardInstance.from_template(DeckFactory.get_card_by_id("spades_5"))
	CardTransformServiceScript.apply(
		c1,
		CardTransformScript.make_set_suit(CardData.Suit.HEART, CardTransformScript.Duration.UNTIL_DISCARD)
	)
	_assert_true("进弃牌堆前有变化", c1.is_transformed())
	dm.discard_card(c1, "test")
	_assert_true("进弃牌堆后变化消失", not c1.is_transformed())
	_assert_eq("进弃牌堆后短名", c1.get_short_text(), "♠5")

	# 已经在弃牌堆里施加的变化，不会立刻失效（下一次进入才失效）
	var c2 = CardInstance.from_template(DeckFactory.get_card_by_id("spades_5"))
	dm.discard_pile.append(c2)
	CardTransformServiceScript.apply(
		c2,
		CardTransformScript.make_set_suit(CardData.Suit.HEART, CardTransformScript.Duration.UNTIL_DISCARD)
	)
	_assert_true("弃牌堆里施加后仍有变化", c2.is_transformed())
	dm.discard_card(c2, "test_again")
	_assert_true("再次进入弃牌堆后失效", not c2.is_transformed())

	# 战斗结束
	var c3 = CardInstance.from_template(DeckFactory.get_card_by_id("spades_5"))
	CardTransformServiceScript.apply(
		c3,
		CardTransformScript.make_set_rank(10, CardTransformScript.Duration.END_OF_BATTLE)
	)
	CardTransformServiceScript.expire_card(c3, CardTransformScript.Duration.END_OF_BATTLE)
	_assert_true("战斗结束变化消失", not c3.is_transformed())
	_assert_eq("战斗结束恢复点数", str(c3.rank), "5")

	# 休息区
	var stats := CharacterStats.new()
	stats.init_from_data(load("res://Data/merlin.tres") as CharacterData)
	var c4 = CardInstance.from_template(DeckFactory.get_card_by_id("spades_5"))
	CardTransformServiceScript.apply(
		c4,
		CardTransformScript.make_set_suit(CardData.Suit.HEART, CardTransformScript.Duration.UNTIL_REST)
	)
	stats.draw_pile = [c4]
	stats.on_rest()
	_assert_true("休息区变化消失", not c4.is_transformed())
	_assert_eq("休息区恢复花色", str(c4.suit), str(CardData.Suit.SPADE))

	# 永久
	var c5 = CardInstance.from_template(DeckFactory.get_card_by_id("spades_5"))
	CardTransformServiceScript.apply(
		c5,
		CardTransformScript.make_set_suit(CardData.Suit.HEART, CardTransformScript.Duration.PERMANENT)
	)
	CardTransformServiceScript.expire_card(c5, CardTransformScript.Duration.END_OF_BATTLE)
	CardTransformServiceScript.expire_card(c5, CardTransformScript.Duration.UNTIL_REST)
	CardTransformServiceScript.expire_card(c5, CardTransformScript.Duration.UNTIL_DISCARD)
	_assert_true("永久变化不失效", c5.is_transformed())


# =========================================================
# 存档
# =========================================================

func _test_save_load() -> void:
	var card = CardInstance.from_template(DeckFactory.get_card_by_id("spades_5"))
	CardTransformServiceScript.apply(
		card,
		CardTransformScript.make_set_suit(CardData.Suit.HEART, CardTransformScript.Duration.UNTIL_REST)
	)
	CardTransformServiceScript.apply(
		card,
		CardTransformScript.make_rank_delta(2, CardTransformScript.Duration.PERMANENT)
	)
	card.corrupted = true
	card.instance_id = "test_iid_1"

	var saved: Array = CharacterStats._serialize_pile([card])
	_assert_eq("存档 base_id", str(saved[0].get("base_id", "")), "spades_5")
	_assert_eq("存档变化数", str(saved[0].get("transforms", []).size()), "2")

	var restored: Array = CharacterStats._deserialize_pile(saved)
	_assert_eq("读档数量", str(restored.size()), "1")
	if restored.size() == 1:
		var r = restored[0]
		_assert_eq("读档短名", r.get_short_text(), "♥7")
		_assert_eq("读档 instance_id", r.instance_id, "test_iid_1")
		_assert_true("读档 corrupted", r.corrupted)
		_assert_eq("读档变化数", str(r.transforms.size()), "2")


# =========================================================
# transform_card 效果
# =========================================================

func _test_effect() -> void:
	var deck := FakeDeck.new()
	var hand := FakeHand.new()
	var pc := FakePc.new()
	pc.hand_manager = hand
	pc.deck_manager = deck

	var c1 = CardInstance.from_template(DeckFactory.get_card_by_id("spades_5"))
	var c2 = CardInstance.from_template(DeckFactory.get_card_by_id("spades_6"))

	# top：抽牌堆顶
	deck.draw_pile = [c1, c2]
	var e1 = TransformCardEffectScript.new()
	e1.setup({
		"source": "draw", "pick": "top", "count": 1,
		"mode": "set_suit", "suit": "HEART", "duration": "until_rest",
	})
	await e1.execute({"deck_manager": deck, "hand_manager": hand, "player_controller": pc})
	_assert_eq("top 改花色", c1.get_short_text(), "♥5")
	_assert_eq("top 只改第一张", c2.get_short_text(), "♠6")

	# all：整个手牌
	var h1 = CardInstance.from_template(DeckFactory.get_card_by_id("spades_5"))
	var h2 = CardInstance.from_template(DeckFactory.get_card_by_id("hearts_6"))
	hand.cards = [h1, h2]
	var e2 = TransformCardEffectScript.new()
	e2.setup({
		"source": "hand", "pick": "all",
		"mode": "set_rank", "rank": 10, "duration": "end_of_battle",
	})
	await e2.execute({"deck_manager": deck, "hand_manager": hand, "player_controller": pc})
	_assert_eq("all h1 rank", str(h1.rank), "10")
	_assert_eq("all h2 rank", str(h2.rank), "10")

	# choose：AutoChoiceProvider 选第一个
	var provider = AutoChoiceProvider.new()
	ChoiceService.install_provider(provider)
	var h3 = CardInstance.from_template(DeckFactory.get_card_by_id("spades_5"))
	hand.cards = [h3]
	var e3 = TransformCardEffectScript.new()
	e3.setup({
		"source": "hand", "pick": "choose", "count": 1,
		"mode": "set_suit", "suit": "choose", "duration": "until_discard",
	})
	await e3.execute({"deck_manager": deck, "hand_manager": hand, "player_controller": pc})
	_assert_eq("choose + suit choose", h3.get_short_text(), "♠5")  # AutoChoice 选第一项 SPADE
	_assert_true("choose 已变化", h3.is_transformed())

	# become
	var h4 = CardInstance.from_template(DeckFactory.get_card_by_id("spades_5"))
	hand.cards = [h4]
	var e4 = TransformCardEffectScript.new()
	e4.setup({
		"source": "hand", "pick": "all",
		"mode": "become", "card_id": "spades_k_venomfang", "duration": "permanent",
	})
	await e4.execute({"deck_manager": deck, "hand_manager": hand, "player_controller": pc})
	_assert_eq("effect become id", h4.id, "spades_k_venomfang")
	_assert_true("effect become special", h4.special != null)


# =========================================================
# 牌型
# =========================================================

func _test_joker_rejection() -> void:
	var joker = CardInstance.from_template(DeckFactory.get_card_by_id("joker_big"))
	var t = CardTransformScript.make_set_suit(CardData.Suit.HEART, CardTransformScript.Duration.PERMANENT)
	_assert_true("大小王不能被变", not CardTransformServiceScript.apply(joker, t))
	_assert_true("大小王保持原样", not joker.is_transformed())

	var normal = CardInstance.from_template(DeckFactory.get_card_by_id("spades_5"))
	var tj = CardTransformScript.make_become("joker_big", CardTransformScript.Duration.PERMANENT)
	_assert_true("不能变成大小王", not CardTransformServiceScript.apply(normal, tj))


func _test_copy_rank() -> void:
	var hand := FakeHand.new()
	var deck := FakeDeck.new()
	var pc := FakePc.new()
	pc.hand_manager = hand
	pc.deck_manager = deck

	var played = CardInstance.from_template(DeckFactory.get_card_by_id("spades_k"))
	var ref = CardInstance.from_template(DeckFactory.get_card_by_id("hearts_7"))
	var target = CardInstance.from_template(DeckFactory.get_card_by_id("spades_5"))
	hand.cards = [played, ref, target]

	var e = TransformCardEffectScript.new()
	e.setup({
		"source": "hand", "pick": "all", "mode": "copy_rank",
		"ref": "hand_first_excluding_played", "duration": "end_of_battle",
	})
	await e.execute({
		"hand_manager": hand, "deck_manager": deck,
		"player_controller": pc, "cards": [played],
	})
	_assert_eq("copy_rank 参照点数", str(ref.rank), "7")
	_assert_eq("copy_rank 目标变成 7", str(target.rank), "7")
	_assert_eq("copy_rank 不包含打出的 K", str(played.rank), "13")
	_assert_true("copy_rank 打出的 K 未被变", not played.is_transformed())

	# source=hand + pick=all 也应排除打出的牌
	var played2 = CardInstance.from_template(DeckFactory.get_card_by_id("diamonds_k_bastion"))
	var h1 = CardInstance.from_template(DeckFactory.get_card_by_id("spades_5"))
	var h2 = CardInstance.from_template(DeckFactory.get_card_by_id("hearts_6"))
	hand.cards = [played2, h1, h2]
	var e2 = TransformCardEffectScript.new()
	e2.setup({
		"source": "hand", "pick": "all", "mode": "set_suit",
		"suit": "DIAMOND", "duration": "until_discard",
	})
	await e2.execute({
		"hand_manager": hand, "deck_manager": deck,
		"player_controller": pc, "cards": [played2],
	})
	_assert_eq("全体手牌变方块 h1", str(h1.suit), str(CardData.Suit.DIAMOND))
	_assert_eq("全体手牌变方块 h2", str(h2.suit), str(CardData.Suit.DIAMOND))
	_assert_eq("全体手牌不包含打出的 K", str(played2.suit), str(CardData.Suit.DIAMOND))  # 它本来就是方块
	_assert_true("打出的 K 未被变", not played2.is_transformed())


func _test_new_content() -> void:
	var temper = SkillLibraryScript.get_skill_by_id("temper")
	_assert_true("调律存在", temper != null)
	if temper != null:
		_assert_eq("调律槽位", temper.slot, "PAIR")
		_assert_eq("调律变 2 张", str(temper.effects[0].params.get("count", 0)), "2")
		_assert_eq("调律抽 2", str(temper.effects[1].params.get("amount", 0)), "2")

	var mold = SkillLibraryScript.get_skill_by_id("mold")
	_assert_true("塑形存在", mold != null)
	if mold != null:
		_assert_eq("塑形变 3 张", str(mold.effects[0].params.get("count", 0)), "3")
		_assert_eq("塑形护甲", str(mold.effects[1].params.get("amount", 0)), "3")

	var refract = SkillLibraryScript.get_skill_by_id("refract")
	_assert_true("折射存在", refract != null)
	if refract != null:
		_assert_eq("折射 3 张", str(refract.effects[0].params.get("count", 0)), "3")
		_assert_eq("折射持续", str(refract.effects[0].params.get("duration", "")), "until_rest")

	var genesis = SkillLibraryScript.get_skill_by_id("genesis")
	_assert_true("返璞存在", genesis != null)
	if genesis != null:
		_assert_eq("返璞持续", str(genesis.effects[0].params.get("duration", "")), "permanent")
		_assert_eq("返璞目标", str(genesis.effects[0].params.get("card_id", "")), "spades_a")

	var assimilate = DeckFactory.get_card_by_id("spades_k_assimilate")
	_assert_true("同化存在", assimilate != null)
	if assimilate != null and assimilate.special != null:
		var acts = assimilate.special.active_sequence.effects
		_assert_eq("同化效果数", str(acts.size()), "1")
		_assert_eq("同化 mode", str(acts[0].params.get("mode", "")), "copy_rank")
		_assert_eq("同化 ref", str(acts[0].params.get("ref", "")), "hand_first_excluding_played")

	var revive = DeckFactory.get_card_by_id("hearts_k_revive")
	_assert_true("回生存在", revive != null)
	if revive != null and revive.special != null:
		var rev_acts = revive.special.active_sequence.effects
		_assert_eq("回生持续", str(rev_acts[0].params.get("duration", "")), "until_rest")
		_assert_eq("回生回收", str(rev_acts[1].params.get("amount", 0)), "3")

	var corrode = DeckFactory.get_card_by_id("clubs_k_corrode")
	_assert_true("侵蚀存在", corrode != null)
	if corrode != null and corrode.special != null:
		var cor_acts = corrode.special.active_sequence.effects
		_assert_eq("侵蚀 source", str(cor_acts[0].params.get("source", "")), "enemy")
		_assert_eq("侵蚀持续", str(cor_acts[0].params.get("duration", "")), "until_discard")
		_assert_eq("侵蚀易伤层数", str(cor_acts[1].params.get("stacks", 0)), "2")

	var bastion = DeckFactory.get_card_by_id("diamonds_k_bastion")
	_assert_true("坚垒存在", bastion != null)
	if bastion != null and bastion.special != null:
		var bas_acts = bastion.special.active_sequence.effects
		_assert_eq("坚垒 pick", str(bas_acts[0].params.get("pick", "")), "all")
		_assert_eq("坚垒 target self", str(bas_acts[1].params.get("target", "")), "self")


func _test_enemy_transform() -> void:
	# 单个敌人
	var ec := FakeEnemyController.new()
	var c1 = CardInstance.from_template(DeckFactory.get_card_by_id("spades_5"))
	ec.cards = [c1]
	var e1 = TransformCardEffectScript.new()
	e1.setup({
		"source": "enemy", "pick": "top",
		"mode": "set_suit", "suit": "HEART", "duration": "until_discard",
	})
	await e1.execute({"enemy_target": ec})
	_assert_eq("敌方单体变花色", c1.get_short_text(), "♥5")
	_assert_true("敌方单体重算计划", ec.replanned > 0)

	# 全体敌人
	var ec2 := FakeEnemyController.new()
	var c2 = CardInstance.from_template(DeckFactory.get_card_by_id("spades_6"))
	ec2.cards = [c2]
	var e2 = TransformCardEffectScript.new()
	e2.setup({
		"source": "all_enemies", "pick": "all",
		"mode": "set_rank", "rank": 10, "duration": "end_of_battle",
	})
	await e2.execute({"enemy_targets": [ec, ec2]})
	_assert_eq("敌方全体 c1 点数", str(c1.rank), "10")
	_assert_eq("敌方全体 c2 点数", str(c2.rank), "10")

	# 敌方牌进入弃牌堆 → until_discard 过期
	var md := MonsterDeck.new()
	var c3 = CardInstance.from_template(DeckFactory.get_card_by_id("spades_5"))
	CardTransformServiceScript.apply(
		c3, CardTransformScript.make_set_suit(CardData.Suit.HEART, CardTransformScript.Duration.UNTIL_DISCARD)
	)
	md.discard([c3])
	_assert_true("敌方弃牌后变牌过期", not c3.is_transformed())


func _test_content() -> void:
	var alchemy = SkillLibraryScript.get_skill_by_id("alchemy")
	_assert_true("炼金技能存在", alchemy != null)
	if alchemy != null:
		_assert_eq("炼金槽位", alchemy.slot, "PAIR")
		_assert_true("炼金使用 transform_card",
			alchemy.effects.size() > 0 and str(alchemy.effects[0].effect_script_path).ends_with("transform_card_effect.gd"))

	var transmute = SkillLibraryScript.get_skill_by_id("transmute")
	_assert_true("变形术存在", transmute != null)
	if transmute != null:
		_assert_true("变形术使用 transform_card",
			transmute.effects.size() > 0 and str(transmute.effects[0].effect_script_path).ends_with("transform_card_effect.gd"))

	var jinx = SkillLibraryScript.get_skill_by_id("jinx")
	_assert_true("干扰技能存在", jinx != null)
	if jinx != null:
		_assert_true("干扰使用 transform_card",
			jinx.effects.size() > 0 and str(jinx.effects[0].effect_script_path).ends_with("transform_card_effect.gd"))
		_assert_eq("干扰 source", str(jinx.effects[0].params.get("source", "")), "enemy")

	var chameleon = DeckFactory.get_card_by_id("clubs_k_chameleon")
	_assert_true("变色卡存在", chameleon != null)
	if chameleon != null:
		_assert_true("变色卡有 special", chameleon.special != null)
		if chameleon.special != null:
			_assert_true("变色卡有 active",
				chameleon.special.has_active())
			_assert_true("变色卡 active 使用 transform_card",
				chameleon.special.active_sequence.effects.size() > 0
				and str(chameleon.special.active_sequence.effects[0].effect_script_path).ends_with("transform_card_effect.gd"))


func _test_card_ui() -> void:
	var scene = load("res://Scenes/CardUI/card_ui.tscn")
	if scene == null:
		_assert_true("CardUI 可加载", false)
		return
	var ui = scene.instantiate()
	add_child(ui)
	await get_tree().process_frame
	var card = CardInstance.from_template(DeckFactory.get_card_by_id("spades_5"))
	CardTransformServiceScript.apply(
		card, CardTransformScript.make_set_suit(CardData.Suit.HEART, CardTransformScript.Duration.PERMANENT)
	)
	ui.card_data = card
	await get_tree().process_frame
	var name_label = ui.get_node_or_null("Panel/VBox/Name")
	_assert_true("变牌卡显示“变”标记",
		name_label != null and name_label.visible and str(name_label.text).contains("变"))


func _test_pattern() -> void:
	var a = CardInstance.from_template(DeckFactory.get_card_by_id("spades_5"))
	var b = CardInstance.from_template(DeckFactory.get_card_by_id("hearts_6"))
	CardTransformServiceScript.apply(
		b, CardTransformScript.make_set_rank(5, CardTransformScript.Duration.PERMANENT)
	)
	var engine := PatternEngine.new()
	var p = engine.detect([a, b])
	_assert_eq("变牌后组成对子", str(p), str(PatternTypes.Type.PAIR))


# =========================================================
# 辅助
# =========================================================

func _finish() -> void:
	Log.d("[test_card_transform] ====== END ======")
	if _failures > 0:
		Log.d("[test_card_transform] FAIL: %d cases" % _failures)
		get_tree().quit(1)
	else:
		Log.d("[test_card_transform] ALL PASS")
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
