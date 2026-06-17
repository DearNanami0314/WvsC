extends Node

# =========================================================
# 受伤三选一集成测试 (Demo 0.7)
# 验证: DamageChoiceEffect → 手牌→就绪→销毁 优先级
# 用法: godot --headless --path . res://tests/integration_damage_choice.tscn
# =========================================================

const DamageChoiceScript := preload("res://Core/Effects/damage_choice_effect.gd")
const EffectStackScript := preload("res://Core/Resolver/effect_stack.gd")
const DeckManagerScript := preload("res://Deck/deck_manager.gd")
const HandManagerScript := preload("res://Deck/hand_manager.gd")
const CardDataScript := preload("res://CustomResources/card_data.gd")

var _died := false


func _ready() -> void:
	print("[integration_damage_choice] ====== START ======")
	var failures := 0

	if Events.has_signal("player_died"):
		Events.player_died.connect(func(): _died = true)

	# ============================================================
	# 测试1: 纯手牌弃置 — 手牌够，不触动就绪堆和弃牌堆
	# ============================================================
	print("--- 测试1: 纯手牌弃置 (5手牌, 受伤3) ---")
	var dm1 := DeckManagerScript.new()
	add_child(dm1)
	var hm1 := HandManagerScript.new()
	add_child(hm1)
	hm1.setup(dm1)

	for i in range(5):
		var c := CardDataScript.new()
		c.id = "h%d" % i; c.rank = 1
		hm1.add_card(c)

	# 就绪堆也放几张，验证不动它
	for i in range(3):
		var c := CardDataScript.new()
		c.id = "d%d" % i; c.rank = 2
		dm1.draw_pile.append(c)
	# 弃牌堆也放几张
	for i in range(2):
		var c := CardDataScript.new()
		c.id = "x%d" % i; c.rank = 3
		dm1.discard_pile.append(c)

	var stack1 := EffectStackScript.new()
	var effect1: BaseEffect = DamageChoiceScript.new()
	effect1.setup({"amount": 3})
	stack1.push(effect1, {
		"hand_manager": hm1, "deck_manager": dm1,
		"effect_stack": stack1, "source": "test1",
	})
	stack1.resolve_all()

	failures += _assert("手牌 5→2", hm1.get_card_count() == 2)
	failures += _assert("弃牌堆 +3", dm1.discard_pile.size() == 5)  # 原有2 + 弃置3
	failures += _assert("就绪堆不变 =3", dm1.draw_pile.size() == 3)
	failures += _assert("销毁区空", dm1.destroyed_pile.size() == 0)
	failures += _assert("未死亡", not _died)

	# ============================================================
	# 测试2: 手牌不够 → 就绪堆补齐
	# ============================================================
	print("--- 测试2: 手牌不够 → 就绪堆补齐 (1手牌, 5就绪, 受伤6) ---")
	_died = false
	var dm2 := DeckManagerScript.new()
	add_child(dm2)
	var hm2 := HandManagerScript.new()
	add_child(hm2)
	hm2.setup(dm2)

	var c := CardDataScript.new(); c.id = "h0"; c.rank = 1
	hm2.add_card(c)

	for i in range(5):
		var dc := CardDataScript.new(); dc.id = "d%d" % i; dc.rank = 2
		dm2.draw_pile.append(dc)
	for i in range(2):
		var xc := CardDataScript.new(); xc.id = "x%d" % i; xc.rank = 3
		dm2.discard_pile.append(xc)

	var stack2 := EffectStackScript.new()
	var effect2: BaseEffect = DamageChoiceScript.new()
	effect2.setup({"amount": 6})
	stack2.push(effect2, {
		"hand_manager": hm2, "deck_manager": dm2,
		"effect_stack": stack2, "source": "test2",
	})
	stack2.resolve_all()

	failures += _assert("手牌 1→0", hm2.get_card_count() == 0)
	failures += _assert("弃牌堆 +1(手牌)+5(就绪)=8", dm2.discard_pile.size() == 8)  # 原有2+1+5
	failures += _assert("就绪堆 5→0", dm2.draw_pile.size() == 0)
	failures += _assert("销毁区空", dm2.destroyed_pile.size() == 0)
	failures += _assert("未死亡", not _died)

	# ============================================================
	# 测试3: 三堆不够 → 死亡 (1手牌, 2就绪, 3弃牌, 受伤8, total=6<8)
	# ============================================================
	print("--- 测试3: 三堆不够 → 死亡 (total=6 < damage=8) ---")
	_died = false
	var dm3 := DeckManagerScript.new()
	add_child(dm3)
	var hm3 := HandManagerScript.new()
	add_child(hm3)
	hm3.setup(dm3)

	var ch := CardDataScript.new(); ch.id = "h0"; ch.rank = 1
	hm3.add_card(ch)

	for i in range(2):
		var dc := CardDataScript.new(); dc.id = "d%d" % i; dc.rank = 2
		dm3.draw_pile.append(dc)
	for i in range(3):
		var xc := CardDataScript.new(); xc.id = "x%d" % i; xc.rank = 3
		dm3.discard_pile.append(xc)

	var stack3 := EffectStackScript.new()
	var effect3: BaseEffect = DamageChoiceScript.new()
	effect3.setup({"amount": 8})
	stack3.push(effect3, {
		"hand_manager": hm3, "deck_manager": dm3,
		"effect_stack": stack3, "source": "test3",
	})
	stack3.resolve_all()

	failures += _assert("触发死亡", _died)
	failures += _assert("牌堆未动 (死亡前保护)", hm3.get_card_count() == 1 and dm3.draw_pile.size() == 2 and dm3.discard_pile.size() == 3)

	# ============================================================
	# 测试3.5: 三堆全用 → 弃牌堆销毁 (1手牌, 2就绪, 5弃牌, 受伤8, total=8≥8)
	# ============================================================
	print("--- 测试3.5: 三堆全用 → 弃牌堆销毁 (total=8 ≥ damage=8) ---")
	_died = false
	var dm35 := DeckManagerScript.new()
	add_child(dm35)
	var hm35 := HandManagerScript.new()
	add_child(hm35)
	hm35.setup(dm35)

	var ch2 := CardDataScript.new(); ch2.id = "h0"; ch2.rank = 1
	hm35.add_card(ch2)
	for i in range(2):
		var dc := CardDataScript.new(); dc.id = "d%d" % i; dc.rank = 2
		dm35.draw_pile.append(dc)
	for i in range(5):
		var xc := CardDataScript.new(); xc.id = "x%d" % i; xc.rank = 3
		dm35.discard_pile.append(xc)

	var stack35 := EffectStackScript.new()
	var effect35: BaseEffect = DamageChoiceScript.new()
	effect35.setup({"amount": 8})
	stack35.push(effect35, {
		"hand_manager": hm35, "deck_manager": dm35,
		"effect_stack": stack35, "source": "test35",
	})
	stack35.resolve_all()

	failures += _assert("手牌 1→0", hm35.get_card_count() == 0)
	failures += _assert("就绪堆 2→0", dm35.draw_pile.size() == 0)
	failures += _assert("弃牌堆 剩3 (5原+1手+2就绪-5销毁)", dm35.discard_pile.size() == 3)
	failures += _assert("销毁区 5张", dm35.destroyed_pile.size() == 5)
	failures += _assert("未死亡", not _died)

	# ============================================================
	# 测试4: 三堆全不够 → 死亡
	# ============================================================
	print("--- 测试4: 三堆全不够 → 死亡 (0手牌, 1就绪, 0弃牌, 受伤5) ---")
	_died = false
	var dm4 := DeckManagerScript.new()
	add_child(dm4)
	var hm4 := HandManagerScript.new()
	add_child(hm4)
	hm4.setup(dm4)

	var dc := CardDataScript.new(); dc.id = "d0"; dc.rank = 2
	dm4.draw_pile.append(dc)

	var stack4 := EffectStackScript.new()
	var effect4: BaseEffect = DamageChoiceScript.new()
	effect4.setup({"amount": 5})
	stack4.push(effect4, {
		"hand_manager": hm4, "deck_manager": dm4,
		"effect_stack": stack4, "source": "test4",
	})
	stack4.resolve_all()

	failures += _assert("触发死亡", _died)
	failures += _assert("就绪堆未动", dm4.draw_pile.size() == 1)

	print("[integration_damage_choice] ====== END ======")
	if failures > 0:
		print("[integration_damage_choice] FAIL: %d case(s)" % failures)
		get_tree().quit(1)
	else:
		print("[integration_damage_choice] ALL PASS")
		get_tree().quit(0)


func _assert(label: String, cond: bool) -> int:
	if cond:
		print("  ✓ %s" % label)
		return 0
	print("  ✗ %s" % label)
	return 1