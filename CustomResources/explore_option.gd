class_name ExploreOption
extends Resource

# =========================================================
# 探索选项 (Demo 1.0)
# 职责：ChoiceNode 中的一个可选项
#   - label: 选项标签（如"研究符文"）
#   - condition: 前置条件（null = 始终可选）
#   - effect: 选择后执行的 StatEffect（直接修改 CharacterStats）
#   - next_node_id: 选择后跳转的节点ID（空 = 用节点的默认 next_node_id）
#   - sets_flags: 选择后设置的角色标记（简化写法，等同 StatEffect.set_flags）
# =========================================================

# -------------------------
# 选项文本
# -------------------------
## 选项标签（按钮上显示的文字）
@export var label: String = ""
## 选项详细说明（鼠标悬停或选中时显示）
@export_multiline var description: String = ""

# -------------------------
# 前置条件
# -------------------------
## 选项出现/可选的条件（null = 始终可选）
@export var condition: ConditionData = null
## 条件不满足时是否隐藏选项（true=隐藏，false=显示但不可选）
@export var hides_if_unmet: bool = true

# -------------------------
# 效果
# -------------------------
## 选择后执行的 StatEffect（直接修改 CharacterStats）
@export var effect: StatEffect = null
## 选择后设置的角色标记（简化写法，等同于 StatEffect.set_flags）
@export var sets_flags: PackedStringArray = PackedStringArray()
## 选择后执行的塔罗牌堆操控效果（如 insert_card 插入隐藏牌）
@export var on_select_manipulations: Array[ConfiguredEffect] = []

# -------------------------
# 流程跳转
# -------------------------
## 选择后跳转的节点ID（空 = 使用节点的默认 next_node_id）
@export var next_node_id: String = ""
