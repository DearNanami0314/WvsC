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
# 前置/后置条件（Demo 1.0 流程引擎用，0.95 预留）
# -------------------------
## 触发此战斗需要的角色标记（全部满足才触发）
@export var required_flags: PackedStringArray = PackedStringArray()
## 胜利后添加的角色标记
@export var victory_flags: PackedStringArray = PackedStringArray()
## 战斗前显示的对话/旁白ID（预留）
@export var pre_battle_dialogue_id: String = ""
## 战斗后显示的对话/旁白ID（预留）
@export var post_battle_dialogue_id: String = ""


# =========================================================
# 运行时辅助方法
# =========================================================

## 获取敌人数量
func get_enemy_count() -> int:
	return enemies.size()

## 获取某敌人的位置
func get_enemy_position(index: int) -> Vector2:
	if layout_mode == LayoutMode.CUSTOM and index < custom_positions.size():
		return custom_positions[index]
	# AUTO 模式：使用内置默认布局
	return _get_auto_position(index, enemies.size())


## AUTO 布局的默认位置（与 BattleController.ENEMY_POSITIONS 一致）
static func _get_auto_position(index: int, total: int) -> Vector2:
	# 5 个固定位置：中央 + 四角
	var positions: Array[Vector2] = [
		Vector2(1046, 432),   # 中央
		Vector2(890,  250),   # 左上
		Vector2(1202, 250),   # 右上
		Vector2(890,  614),   # 左下
		Vector2(1202, 614),   # 右下
	]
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
	return randi_range(gold_reward_min, gold_reward_max)

## 获取敌人行动顺序（空=按数组顺序）
func get_action_order() -> Array[int]:
	if action_order.is_empty():
		var result: Array[int] = []
		for i in enemies.size():
			result.append(i)
		return result
	return action_order.duplicate()
