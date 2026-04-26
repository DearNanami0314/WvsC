class_name BlockEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 护甲效果
# 职责：为目标增加护甲
# 约定：优先调用 add_block()，否则尝试修改 block / stats.block
# =========================================================


func execute(targets: Array, _context: Dictionary = {}) -> void:
	var applied = 0

	for target in targets:
		if target == null:
			continue

		if target is Object and target.has_method("add_block"):
			target.add_block(amount)
			applied += 1
			continue

		if _has_property(target, "block"):
			target.set("block", int(target.get("block")) + amount)
			applied += 1
			continue

		if _has_property(target, "stats") and target.get("stats") != null:
			var stats = target.get("stats")
			if _has_property(stats, "block"):
				stats.set("block", int(stats.get("block")) + amount)
				applied += 1
				continue

	_append_log("护甲效果：amount=%d, applied=%d" % [amount, applied])
