class_name StripBlockEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 削甲效果
# 职责：减少目标护甲，最低不低于 0
# 约定：优先调用 remove_block()，否则尝试修改 block / stats.block
# =========================================================


func execute(targets: Array, _context: Dictionary = {}) -> void:
	var applied = 0

	for target in targets:
		if target == null:
			continue

		if target is Object and target.has_method("remove_block"):
			target.remove_block(amount)
			applied += 1
			continue

		if _has_property(target, "block"):
			target.set("block", maxi(int(target.get("block")) - amount, 0))
			applied += 1
			continue

		if _has_property(target, "stats") and target.get("stats") != null:
			var stats = target.get("stats")
			if _has_property(stats, "block"):
				stats.set("block", maxi(int(stats.get("block")) - amount, 0))
				applied += 1
				continue

	_append_log("削甲效果：amount=%d, applied=%d" % [amount, applied])
