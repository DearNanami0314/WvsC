extends Node

# =========================================================
# 状态系统集成测试 (Deemo 0.7)
# =========================================================

const StatusDataScript := preload("res://CustomResources/status_data.gd")
const StatusTriggerScript := preload("res://CustomResources/status_trigger.gd")
const ConfiguredEffectScript := preload("res://CustomResources/configured_effect.gd")
const EffectStackScript := preload("res://Core/Resolver/effect_stack.gd")
const DamageEffectScript := preload("res://Core/Effects/damage_effect.gd")
const StatusComponentScript := preload("res://Core/Status/status_component.gd")
const DeckManagerScript := preload("res://Deck/deck_manager.gd")

var _damage_count := 0


func _ready() -> void:
	print("[integration_status] ====== START ======")
	var failures := 0
	Events.damage_dealt.connect(_on_damage_dealt)

	# Test1: create_instance
	var poison_data := _make_poison_data()
	var inst := poison_data.create_instance(2)
	failures += _assert("create_instance stacks=2", inst.current_stacks == 2)
	failures += _assert("create_instance duration=3", inst.remaining_duration == 3)

	# Test2: apply_status
	var deck := DeckManagerScript.new()
	add_child(deck)
	deck.discard_pile.append(preload("res://CustomResources/card_data.gd").new())

	var stack := EffectStackScript.new()
	var sc := StatusComponentScript.new()
	add_child(sc)
	sc.setup(stack, null, deck, Phase.Side.PLAYER)

	sc.apply_status(poison_data, 2)
	failures += _assert("apply: 1 status", sc._statuses.size() == 1)
	failures += _assert("apply: stacks=2", sc._statuses[0].current_stacks == 2)
	failures += _assert("apply: periodic registered", sc._periodic_registry.has("turn_start"))

	# Test3: STACK behavior
	sc.apply_status(poison_data, 3)
	failures += _assert("stack: stacks=5", sc._statuses[0].current_stacks == 5)
	failures += _assert("stack: still 1 status", sc._statuses.size() == 1)

	# Test4: REFRESH behavior
	var sd := StatusDataScript.new()
	sd.id = "shield"; sd.max_stacks = 3; sd.default_duration = 4
	sd.stack_behavior = StatusData.StackBehavior.REFRESH
	sc.apply_status(sd, 1)
	sc.apply_status(sd, 5)
	failures += _assert("refresh: stacks=1", sc._statuses[1].current_stacks == 1)
	failures += _assert("refresh: duration=4", sc._statuses[1].remaining_duration == 4)

	# Test5: PERIODIC trigger with stack repeat
	_damage_count = 0
	sc._on_periodic_event("turn_start")
	failures += _assert("periodic: 5 damage events", _damage_count == 5)

	# Test6: remove status
	sc.remove_status(sc._statuses[0])
	failures += _assert("remove: 1 remaining", sc._statuses.size() == 1)
	failures += _assert("remove: periodic cleaned", not sc._periodic_registry.has("turn_start"))

	# Test7: tick duration
	sc._statuses[0].remaining_duration = 1
	sc._tick_durations()
	failures += _assert("tick: empty after expiry", sc._statuses.is_empty())

	# Test8: bare status
	var bare := StatusDataScript.new()
	bare.id = "bare"; bare.max_stacks = 1; bare.default_duration = 1
	sc.apply_status(bare, 1)
	sc._tick_durations()
	failures += _assert("bare: removed cleanly", sc._statuses.is_empty())

	print("[integration_status] ====== END ======")
	if failures > 0:
		print("[integration_status] FAIL: %d case(s)" % failures)
		get_tree().quit(1)
	print("[integration_status] ALL PASS")
	get_tree().quit(0)


func _make_poison_data() -> StatusData:
	var p := StatusDataScript.new()
	p.id = "poison"
	p.status_name = "中毒"
	p.max_stacks = 10
	p.default_duration = 3
	p.stack_behavior = StatusData.StackBehavior.STACK
	var t := StatusTriggerScript.new()
	t.trigger_type = StatusTrigger.TriggerType.PERIODIC
	t.event_name = "turn_start"
	var c := ConfiguredEffectScript.new()
	c.effect_script_path = "res://Core/Effects/damage_effect.gd"
	c.params = {"amount": 1}
	t.effects = [c]
	p.triggers = [t]
	return p


func _on_damage_dealt(_s: String, _t: String, _a: int, _f: int) -> void:
	_damage_count += 1


func _assert(label: String, cond: bool) -> int:
	if cond:
		print("  v %s" % label)
		return 0
	print("  x %s" % label)
	return 1
