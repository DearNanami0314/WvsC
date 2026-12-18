class_name BattleConfig
extends Resource

# =========================================================
# 战斗配置数据 (Demo 0.95)
# 职责：定义一场战斗的完整配置——敌方、战场、规则、奖励
#   - 数据驱动：不同战斗只需创建不同 .tres，零代码改动
#   - 可由关卡流程引擎(Demo 1.0)按节点类型选择对应配置
#
# 与 BattleController 的关系：
#   BattleConfig (.tres) = 战斗原型（静态配置）
#   BattleController 运行时读取 config，初始化战场
# =========================================================

## 全局规则：场上存活敌人上限，同时也是 AUTO 站位数量；超限的生成/召唤一律跳过
const MAX_ENEMIES := 5

# -------------------------
# 战斗元信息
# -------------------------
## 战斗唯一ID（用于日志/存档/剧情标记）
@export var battle_id: String = ""
## 战斗类型
enum BattleType { NORMAL, ELITE, BOSS, EVENT }
@export var battle_type: BattleType = BattleType.NORMAL
## 战斗显示名（如"千面之魔的试炼"）
@export var display_name: String = ""
## 战斗描述（UI 提示用）
@export_multiline var description: String = ""

# -------------------------
# 敌方配置
# -------------------------
## 参战的敌人数据列表（按出场顺序）
## 位置由布局模式自动分配，或用 custom_positions 手动指定
@export var enemies: Array[EnemyData] = []

## 战斗内怪物特化（JSON 数组）：
## [{"index":1,"add_traits":[{"id":"symbiosis","leader":0}],"max_hp":10}]
## index = enemies 数组下标；add_traits 追加词条；其余字段覆盖同名属性
@export var enemy_overrides: Array = []

## 敌人行动顺序（按索引指定，空=按enemies数组顺序0,1,2,...）
## 例如 [1, 0] 表示敌人1先行动，敌人0后行动
@export var action_order: Array[int] = []

## 布局模式
enum LayoutMode { AUTO, CUSTOM }
@export var layout_mode: LayoutMode = LayoutMode.AUTO

## 手动位置（layout_mode = CUSTOM 时生效）
## 留空则按 AUTO 模式自动排列
@export var custom_positions: Array[Vector2] = []

# -------------------------
# 战场信息
# -------------------------
## 背景图路径（留空用默认）
@export var background_texture: Texture2D = null
## 是否允许逃跑（普通战允许，Boss/精英不允许）
@export var can_flee: bool = true
## 战场特殊规则（预留，Demo 1.0 事件战用）
## 如 "no_heal" / "corrosion_fog" / "double_damage"
@export var special_rules: PackedStringArray = PackedStringArray()

# -------------------------
# 初始天气 / 场地
# -------------------------
## 战斗开始时设置的天气（空 = 保留当前周目环境）
@export var initial_weather: EnvironmentData = null
## 战斗开始时设置的场地（空 = 保留当前周目环境）
@export var initial_field: EnvironmentData = null

# -------------------------
# 奖励配置（Demo 1.0 经济系统用，0.95 预留）
# -------------------------
## 金币奖励范围
@export var gold_reward_min: int = 10
@export var gold_reward_max: int = 20
## 是否掉落遗物（Boss/精英战）
@export var drops_relic: bool = false
## 可获得的新卡牌池（留空则不从本战获得卡牌）
@export var card_reward_pool: Array[CardData] = []

# -------------------------
# 对话（Demo 1.0，预留）
# -------------------------
## 战斗前显示的对话/对白ID（预留）
@export var pre_battle_dialogue_id: String = ""
## 战斗后显示的对话/对白ID（预留）
@export var post_battle_dialogue_id: String = ""


# =========================================================
# 运行时辅助方法
# =========================================================

## 获取敌人数量
func get_enemy_count() -> int:
	return enemies.size()

## 获取应用特化后的敌人数据（无特化返回原资源）
func get_enemy_data_for_index(index: int) -> EnemyData:
	if index < 0 or index >= enemies.size():
		return null
	var base: EnemyData = enemies[index]
	if base == null:
		return null
	var override: Dictionary = {}
	for entry in enemy_overrides:
		if entry is Dictionary and int(entry.get("index", -1)) == index:
			override = entry
			break
	if override.is_empty():
		return base
	var d: EnemyData = base.duplicate()
	d.traits = base.traits.duplicate(true)
	d.skills = base.skills.duplicate()
	for t in override.get("add_traits", []):
		d.traits.append(t)
	if override.has("traits") and override["traits"] is Array:
		d.traits = (override["traits"] as Array).duplicate(true)
	for key in ["max_hp", "might", "enemy_name", "description", "danger", "type", "reward_pool",
			"art_path", "time_bar_start", "time_bar_tick", "time_bar_skill_id",
			"has_phase_two", "phase_two_hp_ratio", "phase_two_time_bar_growth"]:
		if override.has(key):
			d.set(key, override[key])
	return d


## AUTO 布局的 5 个固定位置
static func get_auto_positions() -> Array[Vector2]:
	return [
		Vector2(1046, 432),   # 中央
		Vector2(890,  250),   # 左上
		Vector2(1202, 250),   # 右上
		Vector2(890,  614),   # 左下
		Vector2(1202, 614),   # 右下
	]


## 获取某敌人的位置
## occupied_positions：当前已被存活敌人占用的位置；AUTO 下优先填充空闲位置
func get_enemy_position(index: int, occupied_positions: Array = []) -> Vector2:
	if layout_mode == LayoutMode.CUSTOM and index < custom_positions.size():
		return custom_positions[index]
	if not occupied_positions.is_empty():
		for pos in BattleConfig.get_auto_positions():
			if not occupied_positions.has(pos):
				return pos
	# AUTO 模式：使用内置默认布局
	return _get_auto_position(index, enemies.size())


## AUTO 布局的默认位置（与 BattleController.ENEMY_POSITIONS 一致）
static func _get_auto_position(index: int, total: int) -> Vector2:
	var positions: Array[Vector2] = BattleConfig.get_auto_positions()
	if total == 1:
		return positions[0]  # 单敌居中
	if index < positions.size():
		return positions[index]
	return positions[0]  # 超出范围回退到中央


## 是否有特殊规则
func has_special_rule(rule: String) -> bool:
	return rule in special_rules


## 获取随机金币奖励
func get_gold_reward() -> int:
	if gold_reward_max <= gold_reward_min:
		return gold_reward_min
	return RunManager.rand_range_int(gold_reward_min, gold_reward_max)

## 获取敌人行动顺序（空=按数组顺序）
func get_action_order() -> Array[int]:
	if action_order.is_empty():
		var result: Array[int] = []
		for i in enemies.size():
			result.append(i)
		return result
	return action_order.duplicate()
