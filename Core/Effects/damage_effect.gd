class_name DamageEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 伤害效果
# 职责：对目标造成伤害
# 当前兼容：
#   1. target 有 take_damage() 方法
#   2. target == "player" 时，转发到 Events.player_damage_requested
# =========================================================


func execute(targets: Array, context: Dictionary = {}) -> void:
	var source = _get_source_label(context)
	var applied = 0

	for target in targets:
		if target == null:
			continue

		if target is String and str(target) == "player":
			var events_bus = _get_events_bus()
			if events_bus:
				events_bus.player_damage_requested.emit(amount, source)
			applied += 1
			continue

		if target is Object and target.has_method("take_damage"):
			target.take_damage(amount)
			applied += 1

	_append_log("伤害效果：amount=%d, applied=%d, source=%s" % [amount, applied, source])
