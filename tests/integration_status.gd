extends Node

# =========================================================
# 状态系统集成测试 (Demo 0.7)
# 测试新机制：
#   - decays_caster_turn: 释放者回合开始时 -1 层
#   - caster_side: 释放者侧别
#   - tick_decay + PERIODIC: 中毒独立衰减
# =========================================================

const StatusDataScript := preload("res://CustomResources/status_data.gd")
const StatusTriggerScript := preload("res://CustomResources/status_trigger.gd")
const ConfiguredEffectScript := preload("res://CustomResources/configured_effect.gd")
const EffectStackScript := preload("res://Core/Resolver/effect_stack.gd")
const DamageEffectScript := preload("res://Core/Effects/damage_effect.gd")
const StatusComponentScript := preload("res://Core/Status/status_component.gd")
const DeckManagerScript := preload("res://Deck/deck_manager.gd")

var _damage_count := 0


func _ready() ->	void:
	Log.d("[integration_status] ====== START ======")
	var failures := 0
	Events.damage_dealt.connect(_on_damage_dealt)

	# Test1: create_instance
	var poison_data := _make_poison_data()
	var inst := poison_data.create_instance(2)
	failures += _assert("create_instance stacks=2", inst.current_stacks == 2)

	# Test2: apply_status
	var deck := DeckManagerScript.new()
	add_child(deck)
	deck.discard_pile.append(preload("res://CustomResources/card_data.gd").new())

	var stack := EffectStackScript.new()
	var sc := StatusComponentScript.new()
	add_child(sc)
	sc.setup(stack, null, deck, Phase.Side.PLAYER)

	sc.apply_status(poison_data, 2, null, Phase.Side.PLAYER)
	failures += _assert("apply: 1 status", sc._statuses.size() == 1)
	failures += _assert("apply: stacks=2", sc._statuses[0].current_stacks == 2)
	failures += _assert("apply: caster_side=PLAYER", sc._statuses[0].caster_side == Phase.Side.PLAYER)
	failures += _assert("apply: periodic registered", sc._periodic_registry.has("turn_start"))

	# Test3: STACK behavior
	sc.apply_status(poison_data, 3, null, Phase.Side.PLAYER)
	failures += _assert("stack: stacks=5", sc._statuses[0].current_stacks == 5)
	failures += _assert("stack: still 1 status", sc._statuses.size() == 1)

	# Test4: REFRESH behavior — 仅刷新层数，不动 caster_side
	var sd := StatusDataScript.new()
	sd.id = "shield"; sd.max_stacks = 3
	sd.stack_behavior = StatusData.StackBehavior.REFRESH
	sc.apply_status(sd, 1, null, Phase.Side.PLAYER)
	sc.apply_status(sd, 5, null, Phase.Side.ENEMY)
	failures += _assert("refresh: stacks=1", sc._statuses[1].current_stacks == 1)
	failures += _assert("refresh: caster_side overwritten to ENEMY", sc._statuses[1].caster_side == Phase.Side.ENEMY)

	# Test5: PERIODIC trigger with stack repeat
	_damage_count = 0
	sc._on_periodic_event("turn_start")
	failures += _assert("periodic: 5 damage events", _damage_count == 5)

	# Test6: remove status
	sc.remove_status(sc._statuses[0])
	failures += _assert("remove: 1 remaining", sc._statuses.size() == 1)
	failures += _assert("remove: periodic cleaned", not sc._periodic_registry.has("turn_start"))

	# Test7: decays_caster_turn 衰减机制
	var decay_data := StatusDataScript.new()
	decay_data.id = "vuln"; decay_data.max_stacks = 3
	decay_data.decays_caster_turn = true
	decay_data.stack_behavior = StatusData.StackBehavior.STACK
	sc.apply_status(decay_data, 3, null, Phase.Side.PLAYER)
	failures += _assert("decay: stacks=3", sc._statuses[1].current_stacks == 3)
	# 玩家回合开始 → -1
	sc._on_turn_started(Phase.Side.PLAYER)
	failures += _assert("decay: stacks=2 after PLAYER turn_start", sc._statuses[1].current_stacks == 2)
	# 敌人回合开始 → 不衰减（caster_side=PLAYER 升不到 ENEMY）
	sc._on_turn_started(Phase.Side.ENEMY)
	failures += _assert("decay: stacks still 2 after ENEMY turn_start", sc._statuses[1].current_stacks == 2)
	# 玩家回合开始 → -1 → 1
	sc._on_turn_started(Phase.Side.PLAYER)
	failures += _assert("decay: stacks=1 after 2nd PLAYER turn_start", sc._statuses[1].current_stacks == 1)
	# 玩家回合开始 → -1 → 0 → 移除
	sc._on_turn_started(Phase.Side.PLAYER)
	# 注: shield 状态(Test4 施加)仍在, 不移除; 仅 vuln 应被移除 → _statuses 应剩 1 个
	failures += _assert("decay: vuln removed when stacks reach 0", sc._statuses.size() == 1)
	failures += _assert("decay: 剩余的是 shield", sc._statuses.size() == 1 and sc._statuses[0].data.id == "shield")

	Log.d("[integration_status] ====== END ======")
	if failures > 0:
		Log.d("[integration_status] FAIL: %d case(s)" % failures)
		get_tree().quit(1)
	Log.d("[integration_status] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _make_poison_data() -> StatusData:
	var p := StatusDataScript.new()
	p.id = "poison"
	p.status_name = "中毒"
	p.max_stacks = 10
	p.stack_behavior = StatusData.StackBehavior.STACK
	p.tick_decay = 1
	var t := StatusTriggerScript.new()
	t.trigger_type = StatusTrigger.TriggerType.PERIODIC
	t.event_name = "turn_start"
	var c := ConfiguredEffectScript.new()
	c.effect_script_path = "res://Core/Effects/damage_effect.gd"
	c.params = {"amount": 1}
	t.effects = [c]
	p.triggers = [t]
	return p


func _on_damage_dealt(_s: String, _t: String, _a: int, _f: int, _dt: String = "physical") -> void:
	_damage_count += 1


func _assert(label: String, cond: bool) -> int:
	if cond:
		Log.d("  v %s" % label)
		return 0
	Log.d("  x %s" % label)
	return 1