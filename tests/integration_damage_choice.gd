extends Node

# =========================================================
# 受伤三选一 + 二级选牌集成测试 (Demo 0.7)
# 验证 HandCardComponent.absorb_damage_async() + ChoiceService(AutoProvider)
# 用法: godot --headless --path . res://tests/integration_damage_choice.tscn
# =========================================================

const HandCardScript := preload("res://Core/Components/hand_card_component.gd")
const AutoProviderScript := preload("res://Core/Choice/providers/auto_choice_provider.gd")
const EffectStackScript := preload("res://Core/Resolver/effect_stack.gd")
const DeckManagerScript := preload("res://Deck/deck_manager.gd")
const HandManagerScript := preload("res://Deck/hand_manager.gd")
const CardDataScript := preload("res://CustomResources/card_data.gd")

var _died := false


func _ready() -> void:
	Log.d("[integration_damage_choice] ====== START ======")
	var failures := 0
	if Events.has_signal("player_died"):
		Events.player_died.connect(func(): _died = true)

	# 测试1: 弃手牌(一级) → 二级选2张
	Log.d("--- 测试1: 弃手牌 → 选2张 ---")
	var p1 := AutoProviderScript.new(); add_child(p1)
	p1.strategy = "by_id"
	p1.forced_ids = [["discard_hand"], ["card_0", "card_1"]]
	ChoiceService.install_provider(p1)
	var c1 = _make_ctx(5, 3, 2)
	await c1.hand_card.absorb_damage_async("test1", 2)
	failures += _assert("手牌 5→3", c1.hm.get_card_count() == 3)
	failures += _assert("弃牌堆 2→4", c1.dm.discard_pile.size() == 4)
	failures += _assert("就绪堆不变=3", c1.dm.draw_pile.size() == 3)
	failures += _assert("销毁区空", c1.dm.destroyed_pile.size() == 0)

	# 测试2: 弃就绪堆(一级,无二级)
	Log.d("--- 测试2: 弃就绪堆(无二级) ---")
	var p2 := AutoProviderScript.new(); add_child(p2)
	p2.strategy = "by_id"; p2.forced_ids = [["discard_draw"]]
	ChoiceService.install_provider(p2)
	var c2 = _make_ctx(1, 5, 0)
	await c2.hand_card.absorb_damage_async("test2", 3)
	failures += _assert("手牌不变=1", c2.hm.get_card_count() == 1)
	failures += _assert("就绪堆 5→2", c2.dm.draw_pile.size() == 2)
	failures += _assert("弃牌堆 0→3", c2.dm.discard_pile.size() == 3)

	# 测试3: 销毁弃牌堆(一级) → 二级选2张
	Log.d("--- 测试3: 销毁弃牌堆 → 选2张 ---")
	var p3 := AutoProviderScript.new(); add_child(p3)
	p3.strategy = "by_id"; p3.forced_ids = [["destroy_discard"], ["card_0", "card_1"]]
	ChoiceService.install_provider(p3)
	var c3 = _make_ctx(1, 1, 4)
	await c3.hand_card.absorb_damage_async("test3", 2)
	failures += _assert("弃牌堆 4→2", c3.dm.discard_pile.size() == 2)
	failures += _assert("销毁区 0→2", c3.dm.destroyed_pile.size() == 2)
	failures += _assert("手牌不变=1", c3.hm.get_card_count() == 1)

	# 测试4: 三堆都<N → 死亡
	Log.d("--- 测试4: 无单堆可承受 → 死亡 ---")
	_died = false
	var p4 := AutoProviderScript.new(); add_child(p4)
	ChoiceService.install_provider(p4)
	var c4 = _make_ctx(2, 2, 2)
	await c4.hand_card.absorb_damage_async("test4", 3)
	failures += _assert("触发死亡", _died)
	failures += _assert("牌堆未动", c4.hm.get_card_count() == 2 and c4.dm.draw_pile.size() == 2)

	# 测试5: EffectStack 正在 resolve 期间连续受伤（如扑击多段），
	# 每次弃手牌都必须立即生效，不能延后到外层栈结束
	Log.d("--- 测试5: resolve 期间多段受伤逐次生效 ---")
	var p5 := AutoProviderScript.new(); add_child(p5)
	p5.strategy = "by_id"
	p5.forced_ids = [["discard_hand"], ["card_0"], ["discard_hand"], ["card_0"]]
	ChoiceService.install_provider(p5)
	var c5 = _make_ctx(4, 2, 2)
	c5.stack._resolving = true
	await c5.hand_card.absorb_damage_async("hit_1", 1)
	await c5.hand_card.absorb_damage_async("hit_2", 1)
	c5.stack._resolving = false
	failures += _assert("多段受伤：两次弃手牌均立即生效", c5.hm.get_card_count() == 2 and c5.dm.discard_pile.size() == 4)

	Log.d("[integration_damage_choice] ====== END ======")
	if failures > 0:
		Log.d("[integration_damage_choice] FAIL: %d case(s)" % failures)
		get_tree().quit(1)
	else:
		Log.d("[integration_damage_choice] ALL PASS")
		preload("res://Core/Debug/headless_exit.gd").success()


func _make_ctx(hand_n: int, draw_n: int, discard_n: int) -> Dictionary:
	var dm := DeckManagerScript.new(); add_child(dm)
	var hm := HandManagerScript.new(); add_child(hm); hm.setup(dm)
	var stack := EffectStackScript.new()
	for i in range(hand_n):
		var c := CardDataScript.new(); c.id = "h%d" % i; c.rank = (i % 10) + 1
		hm.add_card(c)
	for i in range(draw_n):
		var c := CardDataScript.new(); c.id = "d%d" % i; c.rank = 2
		dm.draw_pile.append(c)
	for i in range(discard_n):
		var c := CardDataScript.new(); c.id = "x%d" % i; c.rank = 3
		dm.discard_pile.append(c)
	var hc := HandCardScript.new(); add_child(hc); hc.setup(hm, dm, stack)
	return {"hm": hm, "dm": dm, "stack": stack, "hand_card": hc}


func _assert(label: String, cond: bool) -> int:
	if cond:
		Log.d("  v %s" % label)
		return 0
	Log.d("  x %s" % label)
	return 1