extends SceneTree

const DamageEffectScript := preload("res://Core/Effects/damage_effect.gd")
const BlockEffectScript := preload("res://Core/Effects/block_effect.gd")
const StripBlockEffectScript := preload("res://Core/Effects/strip_block_effect.gd")
const ReduceBlockEffectScript := preload("res://Core/Effects/reduce_block_effect.gd")
const HealEffectScript := preload("res://Core/Effects/heal_effect.gd")
const DrawEffectScript := preload("res://Core/Effects/draw_effect.gd")
const BuffDrawEffectScript := preload("res://Core/Effects/buff_draw_effect.gd")
const BaseEffectScript := preload("res://Core/Effects/effect_base.gd")


func _init() -> void:
	Log.d("[test_effect_loading] ====== 开始 ======")

	var effects := [
		BaseEffectScript.new(),
		DamageEffectScript.new(),
		BlockEffectScript.new(),
		StripBlockEffectScript.new(),
		ReduceBlockEffectScript.new(),
		HealEffectScript.new(),
		DrawEffectScript.new(),
		BuffDrawEffectScript.new(),
	]

	for effect in effects:
		if effect == null:
			push_error("[test_effect_loading] effect instance is null")
			quit(1)

		effect.setup({"amount": 1})
		effect.execute({})

	Log.d("[test_effect_loading] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()
