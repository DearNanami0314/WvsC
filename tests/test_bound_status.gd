extends Node

# =========================================================
# 束缚状态（Demo 1.9）
# 验证：层数=持续时间、额外弃牌只触发一次、可被净化
# =========================================================

const BOUND := preload("res://Data/Statuses/bound.tres")
const HAND_MANAGER := preload("res://Deck/hand_manager.gd")
const DECK_MANAGER := preload("res://Deck/deck_manager.gd")
const STATUS_COMPONENT := preload("res://Core/Status/status_component.gd")
const EFFECT_STACK := preload("res://Core/Resolver/effect_stack.gd")
const CLEANSE := preload("res://Core/Effects/cleanse_effect.gd")
const PHASE := preload("res://Core/Turn/phase.gd")

var _failures := 0


class FakePlayer extends Node:
	var hand_manager = null
	var deck_manager = null


func _ready() -> void:
	Log.d("[test_bound_status] ====== START ======")
	_test_data()
	_test_stacks_and_extra_discard()
	_test_cleanse()
	Log.d("[test_bound_status] ====== END ======")
	if _failures > 0:
		Log.d("[test_bound_status] FAIL: %d case(s)" % _failures)
		get_tree().quit(1)
		return
	Log.d("[test_bound_status] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _test_data() -> void:
	_assert_true("束缚可加载", BOUND != null)
	if BOUND == null:
		return
	_assert_eq("束缚为负面", str(BOUND.disposition), str(1))
	_assert_true("束缚可净化", BOUND.dispellable)
	_assert_true("技能额外弃牌", BOUND.extra_discard_on_skill)
	_assert_true("受击额外弃牌", BOUND.extra_discard_on_attacked)
	_assert_true("层数作为持续时间", BOUND.decays_caster_turn)
	_assert_eq("束缚最大层数", str(BOUND.max_stacks), "99")


func _test_stacks_and_extra_discard() -> void:
	var player := FakePlayer.new()
	player.name = "Player"
	var dm = DECK_MANAGER.new()
	var hm = HAND_MANAGER.new()
	player.add_child(dm)
	player.add_child(hm)
	hm.setup(dm)
	player.hand_manager = hm
	player.deck_manager = dm
	add_child(player)

	var sc = STATUS_COMPONENT.new()
	sc.name = "StatusComponent"
	player.add_child(sc)
	sc.setup(EFFECT_STACK.new(), player, dm, PHASE.Side.PLAYER)

	for i in range(3):
		var c := CardData.new()
		c.id = "test_%d" % i
		hm.add_card(c)

	sc.apply_status(BOUND, 2)
	_assert_eq("两层束缚", str(sc.get_status_stacks("bound")), "2")

	# 层数是持续时间：一次施法者回合衰减 1
	sc._decay_caster_statuses(PHASE.Side.PLAYER)
	_assert_eq("一层持续=一层时间", str(sc.get_status_stacks("bound")), "1")

	# 层数不放大弃牌次数：每次事件只弃 1 张
	var before := hm.get_card_count()
	sc.discard_for_attacked()
	_assert_eq("受击额外弃 1 张", str(hm.get_card_count()), str(before - 1))
	var after_hit := hm.get_card_count()
	sc.discard_for_skill(true)
	_assert_eq("技能额外弃 1 张", str(hm.get_card_count()), str(after_hit - 1))

	player.queue_free()


func _test_cleanse() -> void:
	var player := FakePlayer.new()
	player.name = "Player"
	var dm = DECK_MANAGER.new()
	var hm = HAND_MANAGER.new()
	player.add_child(dm)
	player.add_child(hm)
	hm.setup(dm)
	player.hand_manager = hm
	player.deck_manager = dm
	add_child(player)

	var sc = STATUS_COMPONENT.new()
	sc.name = "StatusComponent"
	player.add_child(sc)
	sc.setup(EFFECT_STACK.new(), player, dm, PHASE.Side.PLAYER)
	sc.apply_status(BOUND, 2)

	var cleanse = CLEANSE.new()
	cleanse.setup({"target_scope": "self", "filter_mode": "negative"})
	cleanse.execute({"player_controller": player, "targets": [player]})
	_assert_true("负面束缚可被净化", not sc.has_status("bound"))
	_assert_eq("净化后层数=0", str(sc.get_status_stacks("bound")), "0")

	# enemy/self 技能用 target_scope=targets 时，应净化 context 目标
	sc.apply_status(BOUND, 1)
	var target_cleanse = CLEANSE.new()
	target_cleanse.setup({"target_scope": "targets", "filter_mode": "negative", "amount": 1})
	target_cleanse.execute({"targets": [player]})
	_assert_true("target_scope=targets 可净化", not sc.has_status("bound"))

	player.queue_free()


func _assert_true(label: String, value: bool) -> void:
	if value:
		Log.d("  PASS " + label)
	else:
		_failures += 1
		Log.d("  FAIL " + label)


func _assert_eq(label: String, actual: String, expected: String) -> void:
	if actual == expected:
		Log.d("  PASS " + label)
	else:
		_failures += 1
		Log.d("  FAIL %s: 实际=%s 期望=%s" % [label, actual, expected])
