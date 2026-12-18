extends Node

# =========================================================
# 控制台 Skill 指令测试
# 验证：
#   - 单体对敌技能缺目标 → 提示用法
#   - Skill <技能id> <目标id> 能正常发动（淘汰之刃 打 5 点）
# =========================================================

var _failures := 0


func _ready() -> void:
	_failures = 0
	Log.d("[test_console_skill] ====== START ======")

	var scene = load("res://Battle/battle.tscn")
	_assert_true("battle.tscn 可加载", scene != null)
	if scene == null:
		_finish()
		return
	var battle = scene.instantiate()
	add_child(battle)
	await get_tree().process_frame
	await get_tree().process_frame

	# 1) 单体对敌技能缺目标 → 用法提示
	var r0: String = CommandProcessor.execute("Skill culling_blade", battle)
	Log.d("  cmd(no target) => %s" % r0)
	_assert_true("缺目标时提示用法", r0.contains("必须指定目标") or r0.contains("用法"))

	# 2) 有目标 → 发动
	var ctrls: Array = battle.get_enemy_controllers()
	_assert_true("存在敌人", ctrls.size() > 0)
	if ctrls.is_empty():
		_finish()
		return
	var enemy: Node = ctrls[0].get_parent()
	var life = enemy.get_node_or_null("LifeComponent")
	_assert_true("敌人有 LifeComponent", life != null)
	if life == null:
		_finish()
		return

	var hp_before: int = life.current_hp
	var r1: String = CommandProcessor.execute("Skill culling_blade Enemy_0", battle)
	Log.d("  cmd(with target) => %s" % r1)
	await get_tree().process_frame
	await get_tree().process_frame

	_assert_true("发动成功", r1.contains("已发动"))
	# 淘汰之刃：HP>10 → Damage(5)（可能叠加 ♠J 的 bonus_damage）
	var dealt: int = hp_before - int(life.current_hp)
	_assert_true("敌人受到 >=5 点伤害 (实际 %d)" % dealt, dealt >= 5)

	# 3) 毒素激发（新技能）：首次 +5 层，再次释放翻倍
	var p0 := int(BattleQuery.stacks(enemy, "poison"))
	var r2: String = CommandProcessor.execute("Skill poison_burst Enemy_0", battle)
	Log.d("  cmd(poison_burst #1) => %s" % r2)
	await get_tree().process_frame
	var p1 := int(BattleQuery.stacks(enemy, "poison"))
	_assert_true("毒素激发首次 +5 层 (实际 %d, 之前 %d)" % [p1, p0], p1 == p0 + 5)

	var r3: String = CommandProcessor.execute("Skill poison_burst Enemy_0", battle)
	Log.d("  cmd(poison_burst #2) => %s" % r3)
	await get_tree().process_frame
	var p2 := int(BattleQuery.stacks(enemy, "poison"))
	_assert_true("毒素激发再次翻倍 (实际 %d)" % p2, p2 == p1 * 2)

	_finish()


func _finish() -> void:
	Log.d("[test_console_skill] ====== END ======")
	if _failures > 0:
		Log.d("[test_console_skill] FAIL: %d cases" % _failures)
		get_tree().quit(1)
	else:
		Log.d("[test_console_skill] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _assert_eq(label: String, actual: Variant, expected: Variant) -> void:
	if str(actual) == str(expected):
		Log.d("  PASS %s" % label)
		return
	Log.d("  FAIL %s: expected=%s actual=%s" % [label, str(expected), str(actual)])
	_failures += 1


func _assert_true(label: String, cond: bool) -> void:
	if cond:
		Log.d("  PASS %s" % label)
		return
	Log.d("  FAIL %s (期望 true)" % label)
	_failures += 1
