class_name EnvironmentTrigger
extends Resource

# =========================================================
# 天气 / 场地触发器 (Demo 1.7.3)
# 职责：在指定战斗事件发生时，按条件执行一组效果
# =========================================================

enum Event {
	ROUND_START,
	ROUND_END,
	CARD_PLAYED,
	SKILL_USED,
	DAMAGE_DEALT,
	DAMAGE_TAKEN,
	ENVIRONMENT_APPLIED,
	ENVIRONMENT_EXPIRED,
	ENVIRONMENT_REVERTED,
}

@export var event: Event = Event.ROUND_START
## 可选条件表达式（与技能条件同一套作用域）
@export var condition: String = ""
@export var effects: Array[ConfiguredEffect] = []


## 把配置转换为 BaseEffect 实例列表
func create_effects() -> Array:
	var result: Array = []
	for config in effects:
		if config == null or config.effect_script_path.is_empty():
			continue
		var script = load(config.effect_script_path)
		if script == null:
			push_warning("[EnvironmentTrigger] 无法加载效果脚本: %s" % config.effect_script_path)
			continue
		var effect = script.new()
		effect.setup(config.params)
		result.append(effect)
	return result
