extends Node

# =========================================================
# 状态来源隔离 测试（Demo 1.4：buff 牌销毁即失效）
# 验证：
#   - 同 id 不同 source_id 的状态各自独立
#   - get_status_stacks 求和
#   - remove_by_source_prefix 只移除该来源
# 用法：godot --headless --path . res://tests/test_status_source.tscn
# =========================================================

const StatusComponentScript := preload("res://Core/Status/status_component.gd")
const EffectStackScript := preload("res://Core/Resolver/effect_stack.gd")
const THORNS := preload("res://Data/Statuses/thorns.tres")

var _failures := 0


func _ready() -> void:
	Log.d("[test_status_source] ====== START ======")
	_failures = 0

	var sc = StatusComponentScript.new()
	sc.name = "StatusComponent"
	add_child(sc)
	sc.setup(EffectStackScript.new(), null, null, 0)

	# 持有效果来源
	sc.apply_status(THORNS, 1, null, 0, 0, "hold:clubs_j")
	# 普通来源（技能）
	sc.apply_status(THORNS, 2, null, 0, 0, "")

	_assert_eq("两个来源各自独立（2 条）", str(sc.get_statuses().size()), "2")
	_assert_eq("get_status_stacks 求和 = 3", str(sc.get_status_stacks("thorns")), "3")

	# 销毁 ♣J → 移除 hold 来源
	var removed: int = sc.remove_by_source_prefix("hold:")
	_assert_eq("remove_by_source_prefix 移除 1 条", str(removed), "1")
	_assert_eq("剩余荆棘 = 2（技能来源）", str(sc.get_status_stacks("thorns")), "2")
	_assert_eq("剩余条目 1 条", str(sc.get_statuses().size()), "1")

	# 再次施加 hold 来源 → 又能被整体移除
	sc.apply_status(THORNS, 4, null, 0, 0, "hold:clubs_j")
	_assert_eq("重新施加后 = 6", str(sc.get_status_stacks("thorns")), "6")
	sc.remove_by_source_prefix("hold:")
	_assert_eq("再次移除后 = 2", str(sc.get_status_stacks("thorns")), "2")

	Log.d("[test_status_source] ====== END ======")
	if _failures > 0:
		Log.d("[test_status_source] FAIL: %d cases" % _failures)
		get_tree().quit(1)
	else:
		Log.d("[test_status_source] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _assert_eq(label: String, actual: Variant, expected: Variant) -> void:
	if str(actual) == str(expected):
		Log.d("  PASS %s" % label)
	else:
		_failures += 1
		Log.d("  FAIL %s: actual=%s expected=%s" % [label, str(actual), str(expected)])
