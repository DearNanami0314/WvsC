extends Node

# =========================================================
# 减少目标护甲效果（Demo 1.9）
# =========================================================

const REDUCE_BLOCK := preload("res://Core/Effects/reduce_block_effect.gd")
const BLOCK_COMPONENT := preload("res://Core/Components/block_component.gd")
const CSV_SCHEMA := preload("res://addons/csv_tres/core/csv_schema.gd")

var _failures := 0


func _ready() -> void:
	Log.d("[test_reduce_block] ====== START ======")
	_test_amount()
	_test_clear_when_omitted()
	_test_no_block()
	_test_csv_alias()
	Log.d("[test_reduce_block] ====== END ======")
	if _failures > 0:
		Log.d("[test_reduce_block] FAIL: %d case(s)" % _failures)
		get_tree().quit(1)
		return
	Log.d("[test_reduce_block] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _test_amount() -> void:
	var target := _make_target(5)
	var effect = REDUCE_BLOCK.new()
	effect.setup({"amount": 2})
	effect.execute({"targets": [target]})
	_assert_eq("减少 2 点护甲", str(_block_of(target)), "3")
	target.free()


func _test_clear_when_omitted() -> void:
	var target := _make_target(4)
	var effect = REDUCE_BLOCK.new()
	effect.setup({})
	effect.execute({"targets": [target]})
	_assert_eq("不填 amount = 清空护甲", str(_block_of(target)), "0")
	target.free()


func _test_no_block() -> void:
	var target := _make_target(0)
	var effect = REDUCE_BLOCK.new()
	effect.setup({"amount": 3})
	effect.execute({"targets": [target]})
	_assert_eq("无护甲时不产生负数", str(_block_of(target)), "0")
	target.free()


func _test_csv_alias() -> void:
	var aliases := CSV_SCHEMA.effect_alias_map()
	_assert_eq("CSV 别名 reduce_block", str(aliases.get("reduce_block", "")), "res://Core/Effects/reduce_block_effect.gd")


func _make_target(block_value: int) -> Node:
	var target := Node.new()
	target.name = "Target"
	add_child(target)
	var block = BLOCK_COMPONENT.new()
	block.name = "BlockComponent"
	target.add_child(block)
	if block_value > 0:
		block.add_block(block_value)
	return target


func _block_of(target: Node) -> int:
	var block = target.get_node_or_null("BlockComponent")
	return int(block.current_block) if block != null else 0


func _assert_eq(label: String, actual: String, expected: String) -> void:
	if actual == expected:
		Log.d("  PASS " + label)
	else:
		_failures += 1
		Log.d("  FAIL %s: 实际=%s 期望=%s" % [label, actual, expected])
