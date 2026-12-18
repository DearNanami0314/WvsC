class_name CompanionData
extends Resource

# =========================================================
# 随从数据 (Demo 1.8-P5)
# 职责：描述一个随从的展示图与"玩家回合结束时"的固定效果
# 约定：
#   - 随从没有生命/牌/技能，不进入战斗组件体系
#   - 效果完全复用 ConfiguredEffect / EffectStack，等价于一张持有型卡牌的回合末触发
#   - 后续若把随从做成卡牌，可直接把 effects 挂到 CardSpecialData.hold_sequence
# =========================================================

@export_group("Basic")
@export var id: String = ""
@export var companion_name: String = ""
@export_multiline var description: String = ""
## 战斗中显示在玩家角色旁的贴图路径；空则战斗中不显示
@export var icon_path: String = ""

@export_group("Turn End")
## 回合末效果的目标：player / single_enemy / all_enemies
## single_enemy 默认取第一个存活敌人
@export_enum("player", "single_enemy", "all_enemies") var target: String = "player"
## 固定效果序列（按顺序执行）
@export var effects: Array[ConfiguredEffect] = []


# =========================================================
# 公开接口
# =========================================================

## 把配置转换为可执行的 BaseEffect 实例列表
func create_effects() -> Array:
	var result: Array = []
	for config in effects:
		if config == null or config.effect_script_path.is_empty():
			continue
		var script = load(config.effect_script_path)
		if script == null:
			push_warning("[CompanionData] 无法加载效果脚本: %s" % config.effect_script_path)
			continue
		var effect = script.new()
		effect.setup(config.params)
		result.append(effect)
	return result


func has_effects() -> bool:
	return not effects.is_empty()
