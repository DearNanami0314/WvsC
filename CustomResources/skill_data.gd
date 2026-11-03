class_name Skill
extends Resource

# =========================================================
# 技能数据 Resource (Demo 0.6)
# 职责：数据驱动的技能模板，通过 ConfiguredEffect 数组配置效果
# 运行时通过 create_effects() 将配置转换为可执行的 BaseEffect 实例
# =========================================================

const PatternTypesScript = preload("res://Core/Pattern/pattern_types.gd")

enum TargetType {
	NONE,
	SELF,
	PLAYER,
	SINGLE_ENEMY,
	ALL_ENEMIES,
}

enum Rarity {
	COMMON,
	UNCOMMON,
	RARE,
	LEGENDARY,
}

@export_group("Skill Attributes")
@export var id: String = ""
@export var skill_name: String
@export_multiline var description: String
@export var pattern_type: PatternTypes.Type = PatternTypesScript.Type.INVALID
@export var target_type: TargetType = TargetType.SINGLE_ENEMY
@export var rarity: Rarity = Rarity.COMMON
## 该技能天然对应的槽位（PAIR / FLUSH / SPADE / ...）
## 留空时由 pattern_type 推导；SINGLE 技能必须显式填写花色槽位
@export var slot: String = ""

@export_group("Skill Effects")
@export var effects: Array[ConfiguredEffect] = []


## 根据效果配置创建 BaseEffect 实例列表
## 每个实例已通过 setup(params) 完成静态参数注入
## 返回顺序 = 配置顺序（调用方需逆序压入 EffectStack）
func create_effects() -> Array[BaseEffect]:
	var result: Array[BaseEffect] = []

	for config in effects:
		if config == null or config.effect_script_path.is_empty():
			push_warning("[Skill] create_effects 跳过空配置: skill=%s" % skill_name)
			continue

		var effect_script = load(config.effect_script_path)
		if effect_script == null:
			push_warning("[Skill] create_effects 无法加载脚本: path=%s" % config.effect_script_path)
			continue
		var effect: BaseEffect = effect_script.new()
		effect.setup(config.params)
		result.append(effect)

	return result


## 商店/界面上用于确定"这个技能替换哪个槽位"
## 优先用显式 slot；否则用 pattern_type 的枚举名（SINGLE 不推导）
func get_slot_name() -> String:
	var explicit := slot.strip_edges().to_upper()
	if not explicit.is_empty():
		return explicit
	if pattern_type != PatternTypesScript.Type.INVALID \
			and pattern_type != PatternTypesScript.Type.SINGLE:
		var names := PatternTypesScript.Type.keys()
		if pattern_type >= 0 and pattern_type < names.size():
			return str(names[pattern_type])
	return ""


func get_target_type_key() -> String:
	match target_type:
		TargetType.SELF:
			return "self"
		TargetType.PLAYER:
			return "player"
		TargetType.SINGLE_ENEMY:
			return "single_enemy"
		TargetType.ALL_ENEMIES:
			return "all_enemies"
		_:
			return "none"
