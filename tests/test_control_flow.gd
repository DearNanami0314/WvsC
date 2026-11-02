extends Node

# =========================================================
# 控制流效果测试 (Demo 1.6)
# 覆盖：
#   - Sequence 顺序
#   - Conditional 分支 / invert / 空条件 / 解析失败
#   - RepeatUntil while 语义 / max_repeats 兜底
#   - 互相嵌套（Conditional>Sequence、RepeatUntil>Conditional）
#   - 嵌套深度上限中断
#   - ExecuteEffect 即死 / 斩杀无视闪避
# 说明：
#   - 全程复用【同一个 EffectStack】（与生产一致：一个施法者一个栈，
#     resolve_all 会 push/pop 到栈空）
#   - 桩效果通过 context["log"] 共享执行日志（不用 static var）
# =========================================================

const STUB_PATH := "res://tests/stub_effect.gd"

var _failures := 0
var _log: Array = []
var _stack: EffectStack  # 单例复用


func _ready() -> void:
	_stack = EffectStack.new()
	await _run_all()
	_stack = null
	if _failures > 0:
		Log.d("[test_control_flow] FAIL: %d case(s) failed" % _failures)
		get_tree().quit(1)
		return
	Log.d("[test_control_flow] ALL PASS")
	# ⚠ 规避 Godot 4.7.2 引擎退出期崩溃（access violation @ GDScriptLanguage::finish）：
	#   上游 issue #117975：退出清理脚本依赖时，若某脚本持有"链表中下一个脚本"的最后引用
	#   （extends / const preload），会 use-after-free；脚本加载顺序受线程影响 → 随机触发。
	#   4.8 已修复（PR #120976）。测试成功后已无任何需保留的状态，直接结束进程、
	#   跳过有缺陷的引擎清理（Windows 下 TerminateProcess 退出码为 0）。
	#   失败分支仍走正常 quit(1)：即使退出时崩溃，退出码也是非 0，不影响失败判定。
	OS.kill(OS.get_process_id())


func _run_all() -> void:
	Log.d("[test_control_flow] ====== 开始 ======")
	# 可选：命令行 `-- <name>` 只跑指定子用例（诊断用），默认全部
	var args := OS.get_cmdline_user_args()
	var only: String = args[0] if args.size() > 0 else "all"
	if only == "all" or only == "seq":
		await _test_sequence()
	if only == "all" or only == "cond":
		await _test_conditional()
	if only == "all" or only == "rep":
		await _test_repeat_until()
	if only == "all" or only == "nrep":
		await _test_nested_repeat()
	if only == "all" or only == "nest":
		await _test_nesting()
	if only == "all" or only == "depth":
		await _test_depth_guard()
	if only == "all" or only == "exec":
		await _test_execute()
	if only == "all" or only == "shield":
		await _test_execute_bypass_shield()
	if only == "all" or only == "reent":
		await _test_reentrancy_guard()
	Log.d("[test_control_flow] ====== 结束 ======")


# =========================================================
# 用例
# =========================================================

func _test_sequence() -> void:
	_log = []
	_stack.push(_make_sequence(["A", "B", "C"]), _ctx())
	await _stack.resolve_all()
	_assert_eq("Sequence 顺序 A,B,C", _log, ["A", "B", "C"])


func _test_conditional() -> void:
	_log = []
	_stack.push(_make_conditional("true", ["T"], ["F"]), _ctx())
	await _stack.resolve_all()
	_assert_eq("Conditional true 分支", _log, ["T"])

	_log = []
	_stack.push(_make_conditional("false", ["T"], ["F"]), _ctx())
	await _stack.resolve_all()
	_assert_eq("Conditional false 分支", _log, ["F"])

	_log = []
	_stack.push(_make_conditional("true", ["T"], ["F"], true), _ctx())
	await _stack.resolve_all()
	_assert_eq("Conditional invert → false 分支", _log, ["F"])

	_log = []
	_stack.push(_make_conditional("", ["T"], ["F"]), _ctx())
	await _stack.resolve_all()
	_assert_eq("Conditional 空条件 → true", _log, ["T"])

	_log = []
	_stack.push(_make_conditional("1 +", ["T"], ["F"]), _ctx())
	await _stack.resolve_all()
	_assert_eq("Conditional 解析失败 → false", _log, ["F"])


func _test_repeat_until() -> void:
	# while：stop "repeat_count >= 3" → 恰好 3 轮
	_log = []
	_stack.push(_make_repeat(["hit"], "repeat_count >= 3", 10), _ctx())
	await _stack.resolve_all()
	_assert_eq("RepeatUntil while 3 轮", _log, ["hit", "hit", "hit"])

	# while 语义：条件一开始即成立 → 0 轮（非 do-while）
	_log = []
	_stack.push(_make_repeat(["x"], "repeat_count >= 0", 10), _ctx())
	await _stack.resolve_all()
	_assert_eq("RepeatUntil while 0 轮", _log, [])

	# max_repeats 兜底（停止条件永不成立）
	_log = []
	_stack.push(_make_repeat(["y"], "false", 2), _ctx())
	await _stack.resolve_all()
	_assert_eq("RepeatUntil max_repeats 兜底 = 2", _log, ["y", "y"])

	# 条件求值失败 → 立即终止（不能"失败即继续"跑满 max_repeats）
	_log = []
	_stack.push(_make_repeat(["e"], "1 +", 10), _ctx())
	await _stack.resolve_all()
	_assert_eq("RepeatUntil 条件求值失败 → 立即终止", _log, [])


func _test_nested_repeat() -> void:
	# 外层 2 轮 × 内层 3 轮 = 6；内层计数不应继承外层
	_log = []
	var outer := RepeatUntilEffect.new()
	outer.setup({
		"stop_condition": "repeat_count >= 2",
		"max_repeats": 5,
		"repeat_effects": [_make_repeat_config(["in"], "repeat_count >= 3", 10)],
	})
	_stack.push(outer, _ctx())
	await _stack.resolve_all()
	_assert_eq("嵌套循环：内层每轮独立计数", _log, ["in", "in", "in", "in", "in", "in"])


func _test_nesting() -> void:
	# Conditional(true) → 内含一个 Sequence([A,B])
	_log = []
	var outer := ConditionalEffect.new()
	outer.setup({
		"condition": "true",
		"if_true_effects": [_make_sequence_config(["A", "B"])],
	})
	_stack.push(outer, _ctx())
	await _stack.resolve_all()
	_assert_eq("嵌套 Conditional>Sequence", _log, ["A", "B"])

	# RepeatUntil 循环体内含 Conditional
	_log = []
	var rep := RepeatUntilEffect.new()
	rep.setup({
		"stop_condition": "repeat_count >= 2",
		"max_repeats": 5,
		"repeat_effects": [_make_conditional_config("true", ["n"], [])],
	})
	_stack.push(rep, _ctx())
	await _stack.resolve_all()
	_assert_eq("嵌套 RepeatUntil>Conditional", _log, ["n", "n"])


func _test_depth_guard() -> void:
	_log = []
	_stack.push(_make_sequence(["X"]), {"effect_stack": _stack, "log": _log, "_cf_depth": 999})
	await _stack.resolve_all()
	_assert_eq("深度超限 → 中断", _log, [])


func _test_execute() -> void:
	# 构造一个带 EnemyLifeComponent 的目标并即死
	var enemy := Node.new()
	enemy.name = "Enemy_0"
	var life := EnemyLifeComponent.new()
	life.name = "LifeComponent"
	life.max_hp = 5
	enemy.add_child(life)
	add_child(enemy)  # 入树 → LifeComponent._ready 设 current_hp = max_hp

	var ex := ExecuteEffect.new()
	ex.setup({})
	ex.execute({"targets": [enemy], "source": "test"})

	_assert_eq("ExecuteEffect 即死", [life.is_dead()], [true])
	enemy.free()


func _test_execute_bypass_shield() -> void:
	# A：带闪避 → 斩杀无视闪避，直接击杀
	var a := _make_enemy(5, true)
	var life_a := a.get_node("LifeComponent") as EnemyLifeComponent
	var ex := ExecuteEffect.new()
	ex.setup({})
	ex.execute({"targets": [a], "source": "test"})
	_assert_eq("斩杀无视闪避", [life_a.is_dead()], [true])

	# B：带闪避 → 普通无视护甲伤害仍被闪避免疫（对照组）
	var b := _make_enemy(5, true)
	var life_b := b.get_node("LifeComponent") as EnemyLifeComponent
	BattleAPI.deal_damage_ignore_block("test", b, 3, "force")
	_assert_eq("普通伤害仍受闪避", [life_b.current_hp], [5])

	a.free()
	b.free()


func _test_reentrancy_guard() -> void:
	# 结算中再次 resolve_all 不应重入驱动：R 压入 D 后，D 由最外层处理
	# → D 出现在 R 的 "after" 之后（["R","after","D"]）；无守卫则为 ["R","D","after"]
	var r := ControlFlowReentrantStub.new()
	r.setup({"label": "R", "reenter": true})
	_stack.push(r, _ctx())
	await _stack.resolve_all()
	_assert_eq("重入守卫：内层不驱动 pop", _log, ["R", "after", "D"])


func _make_enemy(hp: int, with_shield: bool) -> Node:
	var e := Node.new()
	e.name = "Enemy_x"
	var life := EnemyLifeComponent.new()
	life.name = "LifeComponent"
	life.max_hp = hp
	e.add_child(life)
	if with_shield:
		var sc := StatusComponent.new()
		sc.name = "StatusComponent"
		e.add_child(sc)
	add_child(e)
	if with_shield:
		var sc := e.get_node("StatusComponent") as StatusComponent
		sc.setup(_stack, null, null, 0)
		sc.apply_status(load("res://Data/Statuses/divine_shield.tres"))
	return e


# =========================================================
# 构造辅助
# =========================================================

func _ctx() -> Dictionary:
	_log = []
	return {"effect_stack": _stack, "log": _log}


func _make_config(label: String) -> ConfiguredEffect:
	var c := ConfiguredEffect.new()
	c.effect_script_path = STUB_PATH
	c.params = {"label": label}
	return c


func _make_configs(labels: Array) -> Array:
	var out: Array = []
	for l in labels:
		out.append(_make_config(l))
	return out


func _make_sequence_config(labels: Array) -> ConfiguredEffect:
	var c := ConfiguredEffect.new()
	c.effect_script_path = "res://Core/Effects/sequence_effect.gd"
	c.params = {"effects": _make_configs(labels)}
	return c


func _make_conditional_config(cond: String, true_labels: Array, false_labels: Array) -> ConfiguredEffect:
	var c := ConfiguredEffect.new()
	c.effect_script_path = "res://Core/Effects/conditional_effect.gd"
	c.params = {
		"condition": cond,
		"if_true_effects": _make_configs(true_labels),
		"if_false_effects": _make_configs(false_labels),
	}
	return c


func _make_sequence(labels: Array) -> SequenceEffect:
	var seq := SequenceEffect.new()
	seq.setup({"effects": _make_configs(labels)})
	return seq


func _make_conditional(cond: String, true_labels: Array, false_labels: Array, invert: bool = false) -> ConditionalEffect:
	var c := ConditionalEffect.new()
	c.setup({
		"condition": cond,
		"if_true_effects": _make_configs(true_labels),
		"if_false_effects": _make_configs(false_labels),
		"invert": invert,
	})
	return c


func _make_repeat(labels: Array, stop_cond: String, max_r: int) -> RepeatUntilEffect:
	var r := RepeatUntilEffect.new()
	r.setup({
		"repeat_effects": _make_configs(labels),
		"stop_condition": stop_cond,
		"max_repeats": max_r,
	})
	return r


func _make_repeat_config(labels: Array, stop_cond: String, max_r: int) -> ConfiguredEffect:
	var c := ConfiguredEffect.new()
	c.effect_script_path = "res://Core/Effects/repeat_until_effect.gd"
	c.params = {
		"repeat_effects": _make_configs(labels),
		"stop_condition": stop_cond,
		"max_repeats": max_r,
	}
	return c


# =========================================================
# 断言
# =========================================================

func _assert_eq(label: String, actual: Array, expected: Array) -> void:
	if str(actual) == str(expected):
		Log.d("  ✓ %s" % label)
	else:
		Log.d("  ✗ %s: expected=%s, actual=%s" % [label, str(expected), str(actual)])
		_failures += 1
