class_name NarrativeNode
extends ExploreNodeBase

# =========================================================
# 叙事节点 (Demo 1.0)
# 职责：纯叙事——旁白、对话、过场、剧情导入
#   - 玩家阅读文本后点击"继续"→ 跳转到 next_node_id
#   - 可设置 on_enter_effect（如设置剧情标记）
#   - 典型用法：圆桌厅堂序幕、失败者笔记、场景描述
# =========================================================

# -------------------------
# 叙事内容
# -------------------------
## 叙事正文（支持多行）
@export_multiline var narrative_text: String = ""
## 说话人名（可选，留空则不显示说话人）
@export var speaker: String = ""
## 插画（可选，显示在文本上方）
@export var illustration: Texture2D = null
