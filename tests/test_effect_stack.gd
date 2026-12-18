extends Node

# =========================================================
# EffectStack LIFO 连锁测试 (Demo 0.6)
# 验证：后进先出顺序 + 执行中动态压入连锁
# 不依赖 BattleAPI，使用桩效果记录执行顺序
# =========================================================

const EffectStackScript := preload("res://Core/Resolver/effect_stack.gd")
const BaseEffectScript := preload("res://Core/Effects/effect_base.gd")


# 桩效果：记录自己的标签到共享日志
class StubEffect:
	extends "res://Core/Effects/effect_base.gd"

	var label: String = ""
	var log_ref: Array = []
	var chain_stack = null
	var chain_effect = null
	var priority_chain_stack = null
	var priority_chain_effect = null
	var await_priority = false

	func execute(_context: Dictionary) -> void:
		log_ref.append(label)
		# 若配置了连锁，执行中动态压入
		if chain_stack != null and chain_effect != null:
			chain_stack.push(chain_effect, {})
			chain_effect = null
		if priority_chain_stack != null and priority_chain_effect != null:
			priority_chain_stack.push_priority(priority_chain_effect, {})
			priority_chain_effect = null
			if await_priority:
				await priority_chain_stack.resolve_priority()


func _ready() -> void:
	Log.d("[test_effect_stack] ====== 开始 ======")
	var failures := 0

	# --- 测试1：基本 LIFO 顺序 ---
	# 逆序压入 [C, B, A]（A 在栈顶），弹出顺序应为 A, B, C
	var stack1 = EffectStackScript.new()
	var exec_log: Array = []
	var effects := []
	for tag in ["A", "B", "C"]:
		var e := StubEffect.new()
		e.label = tag
		e.log_ref = exec_log
		effects.append(e)
	# 模拟 SkillResolver 的逆序压入：effects=[A,B,C] → push C, B, A
	for i in range(effects.size() - 1, -1, -1):
		stack1.push(effects[i], {})
	await stack1.resolve_all()
	failures += _assert_eq("基本LIFO顺序", str(exec_log), str(["A", "B", "C"]))

	# --- 测试2：执行中动态压入连锁 ---
	# A 执行时压入 D，D 应在 B、C 之前执行（LIFO）
	var stack2 = EffectStackScript.new()
	var exec_log2: Array = []
	var chain_effect := StubEffect.new()
	chain_effect.label = "D"
	chain_effect.log_ref = exec_log2

	var effects2 := []
	for tag in ["A", "B", "C"]:
		var e := StubEffect.new()
		e.label = tag
		e.log_ref = exec_log2
		effects2.append(e)
	# A 执行时压入 D
	effects2[0].chain_stack = stack2
	effects2[0].chain_effect = chain_effect

	for i in range(effects2.size() - 1, -1, -1):
		stack2.push(effects2[i], {})
	await stack2.resolve_all()
	# 顺序：弹A→执行A→压D→弹D→执行D→弹B→弹C
	failures += _assert_eq("连锁LIFO顺序", str(exec_log2), str(["A", "D", "B", "C"]))

	# --- 测试3：空栈 ---
	var stack3 = EffectStackScript.new()
	failures += _assert_eq("空栈 is_empty", str(stack3.is_empty()), str(true))
	await stack3.resolve_all()
	failures += _assert_eq("空栈 resolve 后仍空", str(stack3.is_empty()), str(true))

	# --- 测试4：push null 被忽略 ---
	var stack4 = EffectStackScript.new()
	stack4.push(null, {})
	failures += _assert_eq("push null 被忽略", str(stack4.is_empty()), str(true))

	# --- 测试5：优先栈先于普通栈执行（插队） ---
	var stack5 = EffectStackScript.new()
	var exec_log5: Array = []
	for i in range(effects.size() - 1, -1, -1):
		effects[i].log_ref = exec_log5
		stack5.push(effects[i], {})
	var p5 := StubEffect.new()
	p5.label = "P"
	p5.log_ref = exec_log5
	stack5.push_priority(p5, {})
	await stack5.resolve_all()
	failures += _assert_eq("优先栈先执行", str(exec_log5), str(["P", "A", "B", "C"]))

	# --- 测试6：普通栈结算中可立即结算优先效果 ---
	var stack6 = EffectStackScript.new()
	var exec_log6: Array = []
	var p6 := StubEffect.new()
	p6.label = "P"
	p6.log_ref = exec_log6
	var a6 := StubEffect.new()
	a6.label = "A"
	a6.log_ref = exec_log6
	a6.priority_chain_stack = stack6
	a6.priority_chain_effect = p6
	a6.await_priority = true
	var b6 := StubEffect.new()
	b6.label = "B"
	b6.log_ref = exec_log6
	stack6.push(b6, {})
	stack6.push(a6, {})
	await stack6.resolve_all()
	failures += _assert_eq("结算中优先效果立即插队", str(exec_log6), str(["A", "P", "B"]))

	Log.d("[test_effect_stack] ====== 结束 ======")
	if failures > 0:
		Log.d("[test_effect_stack] FAIL: %d case(s) failed" % failures)
		get_tree().quit(1)
		return
	Log.d("[test_effect_stack] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _assert_eq(label: String, actual: String, expected: String) -> int:
	if actual == expected:
		Log.d("  ✓ %s" % label)
		return 0
	Log.d("  ✗ %s: expected=%s, actual=%s" % [label, expected, actual])
	return 1
