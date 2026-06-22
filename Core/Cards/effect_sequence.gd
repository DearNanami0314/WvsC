class_name EffectSequence
extends Resource

# =========================================================
# 效果序列 (Demo 0.7) — 一段可复用的 ConfiguredEffect 列表
# 职责：把配置转换为可执行的 BaseEffect 实例（与 Skill.create_effects 同模式）
# 用途：特殊牌(JQK/Joker)的 hold/trigger/active 行为，全部数据驱动
# =========================================================

@export var effects: Array[ConfiguredEffect] = []


## 把配置转换为 BaseEffect 实例列表（已 setup 参数）
func create_effects() -> Array:
	var result: Array = []
	for config in effects:
		if config == null or config.effect_script_path.is_empty():
			continue
		var script = load(config.effect_script_path)
		if script == null:
			push_warning("[EffectSequence] 无法加载脚本: %s" % config.effect_script_path)
			continue
		var effect = script.new()
		effect.setup(config.params)
		result.append(effect)
	return result


func is_empty() -> bool:
	return effects.is_empty()