class_name ChoiceNode
extends ExploreNodeBase

# =========================================================
# 选择节点 (Demo 1.0)
# 职责：事件抉择——展示描述 + 选项列表，玩家选择一个
#   - 每个选项是 ExploreOption（label + condition + effect + next_node_id）
#   - 选项可有前置条件（不满足时隐藏或不可选）
#   - 典型用法：神秘符文（研究/忽略）、流浪商人遭遇
# =========================================================

# -------------------------
# 事件内容
# -------------------------
## 事件描述文本（选项上方显示）
@export_multiline var event_text: String = ""
## 插画（可选）
@export var illustration: Texture2D = null

# -------------------------
# 选项
# -------------------------
## 可选项列表
@export var options: Array[ExploreOption] = []
