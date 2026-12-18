extends Node

# =========================================================
# Demo 1.7.3 天气 / 场地系统回归测试
# 覆盖：默认环境、设置/替换/刷新、自然结束回默认、
#       默认不 tick、存档、数值修正、条件查询
# =========================================================

var _failures := 0


func _ready() -> void:
	Log.d("[test_environment] ====== START ======")
	_failures = 0

	# 默认环境
	var w_default := EnvironmentLibrary.get_default(EnvironmentData.Kind.WEATHER)
	var f_default := EnvironmentLibrary.get_default(EnvironmentData.Kind.FIELD)
	_assert_true("默认天气存在", w_default != null)
	_assert_true("默认场地存在", f_default != null)
	if w_default != null:
		_assert_eq("默认天气 id", w_default.id, "serenity")
	if f_default != null:
		_assert_eq("默认场地 id", f_default.id, "void")

	var st := EnvironmentState.new()
	_assert_eq("初始天气", st.active_id(EnvironmentData.Kind.WEATHER), "serenity")
	_assert_eq("初始场地", st.active_id(EnvironmentData.Kind.FIELD), "void")
	_assert_eq("初始天气剩余", str(st.remaining(EnvironmentData.Kind.WEATHER)), "-1")

	# 默认不 tick
	st.tick_all("test")
	_assert_eq("默认天气不 tick", st.active_id(EnvironmentData.Kind.WEATHER), "serenity")

	# 设置 → tick → 回默认
	st.set_environment(EnvironmentData.Kind.WEATHER, "weather_1", 2, "replace", "test")
	_assert_eq("设置天气1", st.active_id(EnvironmentData.Kind.WEATHER), "weather_1")
	_assert_eq("天气1 剩余", str(st.remaining(EnvironmentData.Kind.WEATHER)), "2")
	st.tick_kind(EnvironmentData.Kind.WEATHER, "test")
	_assert_eq("tick 1 后剩余", str(st.remaining(EnvironmentData.Kind.WEATHER)), "1")
	st.tick_kind(EnvironmentData.Kind.WEATHER, "test")
	_assert_eq("自然结束回宁静",
		st.active_id(EnvironmentData.Kind.WEATHER), "serenity")

	# 替换：旧环境不触发回默认
	st.set_environment(EnvironmentData.Kind.FIELD, "field_2", 2, "replace", "test")
	st.set_environment(EnvironmentData.Kind.FIELD, "field_3", 3, "replace", "test")
	_assert_eq("场地被替换为场地3", st.active_id(EnvironmentData.Kind.FIELD), "field_3")
	st.tick_kind(EnvironmentData.Kind.FIELD, "test")
	st.tick_kind(EnvironmentData.Kind.FIELD, "test")
	_assert_eq("场地3 tick 2 后仍为场地3",
		st.active_id(EnvironmentData.Kind.FIELD), "field_3")
	st.tick_kind(EnvironmentData.Kind.FIELD, "test")
	_assert_eq("场地3 自然结束回虚空",
		st.active_id(EnvironmentData.Kind.FIELD), "void")

	# 刷新 / 延长
	st.set_environment(EnvironmentData.Kind.WEATHER, "weather_2", 2, "replace", "test")
	st.set_environment(EnvironmentData.Kind.WEATHER, "weather_2", 3, "refresh", "test")
	_assert_eq("同 ID 刷新", str(st.remaining(EnvironmentData.Kind.WEATHER)), "3")
	st.set_environment(EnvironmentData.Kind.WEATHER, "weather_2", 2, "extend", "test")
	_assert_eq("同 ID 延长", str(st.remaining(EnvironmentData.Kind.WEATHER)), "5")

	# 存档
	var saved := st.to_dict()
	var st2 := EnvironmentState.from_dict(saved)
	_assert_eq("存档天气 id", st2.active_id(EnvironmentData.Kind.WEATHER), "weather_2")
	_assert_eq("存档天气剩余", str(st2.remaining(EnvironmentData.Kind.WEATHER)), "5")
	_assert_eq("存档场地", st2.active_id(EnvironmentData.Kind.FIELD), "void")

	# 数值修正
	var w1 := EnvironmentLibrary.get_entry("weather_1")
	var old_mods = w1.modifiers
	w1.modifiers = {
		"damage_multiplier_by_type": {"poison": 2.0},
		"heal_bonus": 1,
		"block_bonus": 2,
		"draw_bonus": 1,
		"status_stacks_bonus": 1,
	}
	st.set_environment(EnvironmentData.Kind.WEATHER, "weather_1", 3, "replace", "test")
	_assert_eq("毒伤害倍率", str(st.get_damage_multiplier("poison")), "2.0")
	_assert_eq("治疗加成", str(st.get_bonus("heal_bonus")), "1")
	_assert_eq("护甲加成", str(st.get_bonus("block_bonus")), "2")
	_assert_eq("抽牌加成", str(st.get_bonus("draw_bonus")), "1")
	_assert_eq("状态层数加成", str(st.get_bonus("status_stacks_bonus")), "1")
	w1.modifiers = old_mods

	# 条件查询（通过 RunManager.run_state）
	var old_rs = RunManager.run_state
	var rs := RunState.new()
	rs.environment_state = st
	RunManager.run_state = rs
	_assert_true("q.weather_is", ConditionEvaluator.evaluate('q.weather_is("weather_1")', {}).get("value", false))
	var snap := BattleQuery.snapshot({})
	_assert_eq("info.weather_id", str(snap.get("weather_id", "")), "weather_1")
	_assert_eq("info.weather_remaining", str(snap.get("weather_remaining", 0)), "3")
	RunManager.run_state = old_rs

	# 触发器：round_start 给玩家加护甲
	await _test_trigger()

	_finish()


func _test_trigger() -> void:
	var scene = load("res://Battle/battle.tscn")
	if scene == null:
		_assert_true("battle.tscn 可加载", false)
		return
	var battle = scene.instantiate()
	add_child(battle)
	await get_tree().process_frame
	await get_tree().process_frame

	var be = battle.get("battle_environment")
	var pc = battle.get_node_or_null("PlayerController")
	_assert_true("BattleEnvironment 存在", be != null)
	_assert_true("PlayerController 存在", pc != null)
	if be == null or pc == null:
		return

	var env := EnvironmentLibrary.get_entry("weather_1")
	var old_triggers = env.triggers
	var trig := EnvironmentTrigger.new()
	trig.event = EnvironmentTrigger.Event.ROUND_START
	var ce := ConfiguredEffect.new()
	ce.effect_script_path = "res://Core/Effects/block_effect.gd"
	ce.params = {"amount": 2, "target": "self"}
	trig.effects = [ce]
	env.triggers = [trig]

	be.set_weather("weather_1", 3, "replace", "test")
	var block = pc.get_node_or_null("BlockComponent")
	var before: int = block.current_block if block != null else 0
	await be._fire("round_start", {})
	_assert_eq("环境触发器加护甲",
		str(block.current_block if block != null else 0), str(before + 2))

	# 完整一轮 tick：第二次玩家回合开始
	await be._on_turn_started(Phase.Side.PLAYER)
	_assert_eq("完整轮后天气剩余",
		str(be.state.remaining(EnvironmentData.Kind.WEATHER)), "2")

	env.triggers = old_triggers


func _finish() -> void:
	Log.d("[test_environment] ====== END ======")
	if _failures > 0:
		Log.d("[test_environment] FAIL: %d cases" % _failures)
		get_tree().quit(1)
	else:
		Log.d("[test_environment] ALL PASS")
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
