extends SceneTree

const EffectBaseScript := preload("res://Core/Effects/effect_base.gd")
const DamageEffectScript := preload("res://Core/Effects/damage_effect.gd")
const BlockEffectScript := preload("res://Core/Effects/block_effect.gd")
const StripBlockEffectScript := preload("res://Core/Effects/strip_block_effect.gd")
const HealEffectScript := preload("res://Core/Effects/heal_effect.gd")
const DrawEffectScript := preload("res://Core/Effects/draw_effect.gd")
const BuffDrawEffectScript := preload("res://Core/Effects/buff_draw_effect.gd")


func _init() -> void:
	print("[test_effect_loading] ====== 开始 ======")

	var effects := [
		EffectBaseScript.new(),
		DamageEffectScript.new(),
		BlockEffectScript.new(),
		StripBlockEffectScript.new(),
		HealEffectScript.new(),
		DrawEffectScript.new(),
		BuffDrawEffectScript.new(),
	]

	for effect in effects:
		if effect == null:
			push_error("[test_effect_loading] effect instance is null")
			quit(1)

		effect.amount = 1
		effect.execute([], {})

	print("[test_effect_loading] ALL PASS")
	quit(0)
