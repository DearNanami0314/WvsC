class_name ExploreOption
extends Resource

# =========================================================
# 探索选项 (Demo 1.0)
# 职责：ChoiceNode 中的一个可选项
#   - label: 选项标签（如"研究符文"）
#   - condition: 前置条件（null = 始终可选）
#   - effect: 选择后执行的 StatEffect（直接修改 CharacterStats）
#   - on_select_effects: 选择后执行的 ConfiguredEffect 列表（设置 flag、塔罗操纵等）
#   - next_node_id: 选择后跳转的节点ID（空 = 用节点的默认 next_node_id）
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
## 选择后执行的通用效果（设置 flag、塔罗牌堆操控等）
@export var on_select_effects: Array[ConfiguredEffect] = []

# -------------------------
# 流程跳转
# -------------------------
## 选择后跳转的节点ID（空 = 使用节点的默认 next_node_id）
@export var next_node_id: String = ""
## 固定四分支模型的 branch 索引（1~4；0 = 使用 next_node_id）
@export_range(0, 4) var branch_index: int = 0
