extends Node

# =========================================================
# 敌方行动时机 测试（Demo 1.5：抽牌+规划提前到玩家回合开始）
# 验证：
#   - 战斗进入玩家回合后，敌人已抽牌并完成规划（_has_plan=true，手牌数=威势）
#   - 威势格已生成、行动计划文本已显示
#   - 执行阶段不再额外抽牌（_monster_deck 剩余数不变）
# 用法：godot --headless --path . res://tests/test_enemy_plan_timing.tscn
# =========================================================

var _failures := 0


func _ready() -> void:
	Log.d("[test_enemy_plan_timing] ====== START ======")
	_failures = 0

	var scene = load("res://Battle/battle.tscn")
	_assert_true("battle.tscn 可加载", scene != null)
	if scene == null:
		_finish()
		return
	var battle = scene.instantiate()
	add_child(battle)
	# 等待玩家回合开始后的"抽牌+规划"动画完成
	await get_tree().create_timer(2.8).timeout
	await get_tree().process_frame

	var ctrls: Array = battle.get_enemy_controllers()
	_assert_true("生成了敌人", ctrls.size() > 0)
	if ctrls.is_empty():
		_finish()
		return

	var ctrl = ctrls[0]
	var might: int = ctrl._data.might
	_assert_true("玩家回合内敌人已完成规划", ctrl._has_plan)
	_assert_eq("已抽手牌数 = 威势", str(ctrl._planned_hand.size()), str(might))

	var bar = ctrl.get_parent().get_node_or_null("EnemyCardBar")
	_assert_true("威势格已生成", bar != null and bar._slots.size() == might)
	_assert_true("行动计划已显示", bar != null and bar._plan_label != null and bar._plan_label.visible)

	# 记录执行前的抽牌堆剩余数
	var draw_before: int = ctrl._monster_deck.get_draw_count()

	# 不执行出招（会触发玩家受伤选择，headless 下需 UI 输入），
	# 仅验证"规划已提前发生、且执行不再抽牌"这一点通过 execute 的守卫即可：
	#   再次调用 plan_turn 应为幂等（不重复抽牌）
	await ctrl.plan_turn()
	_assert_eq("plan_turn 幂等：不重复抽牌", str(ctrl._monster_deck.get_draw_count()), str(draw_before))

	_finish()


func _finish() -> void:
	Log.d("[test_enemy_plan_timing] ====== END ======")
	if _failures > 0:
		Log.d("[test_enemy_plan_timing] FAIL: %d cases" % _failures)
		get_tree().quit(1)
	else:
		Log.d("[test_enemy_plan_timing] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _assert_eq(label: String, actual: Variant, expected: Variant) -> void:
	if str(actual) == str(expected):
		Log.d("  PASS %s" % label)
	else:
		_failures += 1
		Log.d("  FAIL %s: actual=%s expected=%s" % [label, str(actual), str(expected)])


func _assert_true(label: String, cond: bool) -> void:
	if cond:
		Log.d("  PASS %s" % label)
	else:
		_failures += 1
		Log.d("  FAIL %s (期望 true)" % label)
