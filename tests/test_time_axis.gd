extends Node

# =========================================================
# 共享时间轴回归测试 (Demo 1.8-P3)
# 覆盖：混沌因子数据、共享轴推进/触发/复位、暂停、额外推进、
#       敌方非单张技能实际伤害推进、玩家 adjust_time_bar 效果
# =========================================================

const TIME_AXIS_SCRIPT := preload("res://Core/Combat/time_axis.gd")
const ADJUST_EFFECT := preload("res://Core/Effects/adjust_time_bar_effect.gd")
const TRAIT_REGISTRY := preload("res://Generated/enemy_trait_registry.gd")
const ENEMY_REGISTRY := preload("res://Generated/enemy_registry.gd")

var _failures := 0


class StubCtrl:
	extends Node

	var _enemy_index := 0
	var position := 12
	var start := 12
	var active := false
	var queued: Array = []
	var dead := false
	var extra := 0

	func setup_time_axis(s: int, _skill_id: String) -> void:
		start = s
		position = s
		active = true

	func set_axis_position(p: int) -> void:
		position = p

	func queue_time_axis_skill(skill_id: String) -> void:
		queued.append(skill_id)

	func is_time_axis_dead() -> bool:
		return dead

	func get_time_bar_extra_tick() -> int:
		return extra


func _ready() -> void:
	Log.d("[test_time_axis] ====== START ======")
	_test_data()
	_test_axis_basic()
	_test_axis_pause_extra()
	await _test_enemy_skill_window()

	Log.d("[test_time_axis] ====== END ======")
	if _failures > 0:
		Log.d("[test_time_axis] FAIL: %d case(s)" % _failures)
		get_tree().quit(1)
		return
	Log.d("[test_time_axis] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


# =========================================================
# 数据
# =========================================================

func _test_data() -> void:
	var trait_data = TRAIT_REGISTRY.get_entry("chaos_factor")
	_assert_true("混沌因子词条存在", trait_data != null)
	if trait_data != null:
		_assert_eq("混沌因子 handler", str(trait_data.handler), "time_axis")

	var boss = ENEMY_REGISTRY.get_entry("boss_tentacle")
	_assert_true("Boss 数据存在", boss != null)
	if boss != null:
		_assert_eq("Boss 词条数量", str(boss.traits.size()), "1")
		if boss.traits.size() > 0:
			var spec: Dictionary = boss.traits[0]
			_assert_eq("Boss 词条 id", str(spec.get("id", "")), "chaos_factor")
			_assert_eq("Boss token 起点", str(int(spec.get("start", -1))), "12")

	var priest = ENEMY_REGISTRY.get_entry("fanatic_priest")
	if priest != null and priest.traits.size() > 0:
		var spec2: Dictionary = priest.traits[0]
		_assert_eq("祭司 token 起点", str(int(spec2.get("start", -1))), "10")


# =========================================================
# 共享轴
# =========================================================

func _test_axis_basic() -> void:
	var axis = TIME_AXIS_SCRIPT.new()
	var a := StubCtrl.new()
	a.name = "A"
	a._enemy_index = 0
	var b := StubCtrl.new()
	b.name = "B"
	b._enemy_index = 1

	axis.register(a, 12, "a_skill")
	axis.register(b, 10, "b_skill")
	_assert_eq("注册 2 个 token", str(axis.active_count()), "2")
	_assert_eq("A 起点", str(a.position), "12")
	_assert_eq("B 起点", str(b.position), "10")

	axis.advance(1)
	_assert_eq("推进后 A", str(a.position), "11")
	_assert_eq("推进后 B", str(b.position), "9")

	axis.advance(9)
	_assert_eq("B 到点前 A", str(a.position), "2")
	_assert_eq("B 到点后复位", str(b.position), "10")
	_assert_eq("B 排队技能", str(b.queued), "[\"b_skill\"]")
	_assert_eq("待执行 1 个", str(axis.take_pending().size()), "1")
	_assert_eq("待执行已清空", str(axis.take_pending().size()), "0")

	axis.advance(2)
	_assert_eq("A 到点后复位", str(a.position), "12")
	_assert_eq("A 排队技能", str(a.queued), "[\"a_skill\"]")

	# 轮末 -1
	axis.reset_all()
	axis.advance_round_end()
	_assert_eq("轮末 A", str(a.position), "11")
	_assert_eq("轮末 B", str(b.position), "9")

	# 延迟 / 复位
	axis.delay_all(3)
	_assert_eq("延迟 A 不超过起点", str(a.position), "12")
	_assert_eq("延迟 B 不超过起点", str(b.position), "10")

	axis.advance(2)
	axis.reset_all()
	_assert_eq("reset A", str(a.position), "12")
	_assert_eq("reset B", str(b.position), "10")

	a.free()
	b.free()


func _test_axis_pause_extra() -> void:
	var axis = TIME_AXIS_SCRIPT.new()
	var a := StubCtrl.new()
	a.name = "A"
	var b := StubCtrl.new()
	b.name = "B"
	axis.register(a, 12, "a_skill")
	axis.register(b, 10, "b_skill")

	axis.pause(2)
	axis.advance(1)
	_assert_eq("暂停时伤害推进无效", str(a.position), "12")
	axis.advance_round_end()
	_assert_eq("暂停第 1 轮不推进", str(a.position), "12")
	axis.advance_round_end()
	_assert_eq("暂停第 2 轮不推进", str(a.position), "12")
	axis.advance_round_end()
	_assert_eq("暂停结束后推进", str(a.position), "11")
	_assert_eq("暂停结束后 B", str(b.position), "9")

	# 二阶段额外推进：B 每轮多走 1 格
	b.extra = 1
	axis.reset_all()
	axis.advance_round_end()
	_assert_eq("A 轮末 -1", str(a.position), "11")
	_assert_eq("B 轮末 -2", str(b.position), "8")

	a.free()
	b.free()


# =========================================================
# 敌方技能伤害窗口
# =========================================================

func _test_enemy_skill_window() -> void:
	var scene = load("res://Battle/battle.tscn")
	if scene == null:
		_assert_true("battle.tscn 可加载", false)
		return
	var battle = scene.instantiate()
	add_child(battle)
	await get_tree().create_timer(2.0).timeout

	var ctrls: Array = battle.get_enemy_controllers()
	_assert_true("生成 Boss", ctrls.size() > 0)
	if ctrls.is_empty():
		battle.queue_free()
		return
	var ctrl = ctrls[0]
	_assert_true("Boss 有共享时间轴", battle.get("time_axis") != null)
	_assert_true("Boss 注册了 token", bool(ctrl.time_bar_active))
	_assert_eq("Boss token 起点", str(ctrl.time_bar_position), "12")

	var pair_skill := _make_self_damage_skill("test_pair", PatternTypes.Type.PAIR)
	await ctrl._execute_skill(pair_skill, [])
	_assert_eq("非单张技能推进所有 token", str(ctrl.time_bar_position), "11")

	var single_skill := _make_self_damage_skill("test_single", PatternTypes.Type.SINGLE)
	await ctrl._execute_skill(single_skill, [])
	_assert_eq("单张技能不推进", str(ctrl.time_bar_position), "11")

	var trigger_skill := _make_self_damage_skill("test_trigger", PatternTypes.Type.INVALID)
	await ctrl._execute_skill(trigger_skill, [])
	_assert_eq("时间轴触发技能不推进", str(ctrl.time_bar_position), "11")

	# 玩家效果：整条轴 advance / delay / pause / reset
	var eff = ADJUST_EFFECT.new()
	var ctx := {"player_controller": battle.player_controller}

	eff.setup({"mode": "advance", "amount": 1})
	eff.execute(ctx)
	_assert_eq("玩家效果推进", str(ctrl.time_bar_position), "10")

	eff.setup({"mode": "delay", "amount": 2})
	eff.execute(ctx)
	_assert_eq("玩家效果延迟（回到 12）", str(ctrl.time_bar_position), "12")

	eff.setup({"mode": "advance", "amount": 3})
	eff.execute(ctx)
	eff.setup({"mode": "reset"})
	eff.execute(ctx)
	_assert_eq("玩家效果 reset", str(ctrl.time_bar_position), "12")

	# 到点触发 → 效果栈为空后 flush 立即执行（用祭司祈祷：自身 +2 护甲）
	var axis = battle.get("time_axis")
	axis.paused_rounds = 0
	axis.register(ctrl, 1, "priest_pray")
	var block_comp = ctrl.get_parent().get_node_or_null("BlockComponent")
	var block_before := int(block_comp.current_block) if block_comp != null else 0
	axis.advance_round_end()
	await battle.flush_time_axis_triggers()
	_assert_eq("触发后 token 复位", str(ctrl.time_bar_position), "1")
	if block_comp != null:
		_assert_eq("到点技能立即执行（护甲 +2）", str(block_comp.current_block), str(block_before + 2))

	eff.setup({"mode": "pause", "amount": 1})
	eff.execute(ctx)
	_assert_eq("玩家效果暂停", str(axis.paused_rounds), "1")

	battle.queue_free()
	await get_tree().process_frame


func _make_self_damage_skill(skill_id: String, pattern: int) -> EnemySkill:
	var skill := EnemySkill.new()
	skill.id = skill_id
	skill.skill_name = skill_id
	skill.pattern_type = pattern
	skill.target_type = Skill.TargetType.SELF
	var ce := ConfiguredEffect.new()
	ce.effect_script_path = "res://Core/Effects/damage_effect.gd"
	ce.params = {"amount": 1, "target": "self"}
	skill.effects.append(ce)
	return skill


# =========================================================
# 断言
# =========================================================

func _assert_true(label: String, cond: bool) -> void:
	if cond:
		Log.d("  PASS %s" % label)
	else:
		_failures += 1
		Log.d("  FAIL %s (期望 true)" % label)


func _assert_eq(label: String, actual: Variant, expected: Variant) -> void:
	if str(actual) == str(expected):
		Log.d("  PASS %s" % label)
	else:
		_failures += 1
		Log.d("  FAIL %s: actual=%s expected=%s" % [label, str(actual), str(expected)])
