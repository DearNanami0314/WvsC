class_name SettlementNode
extends ExploreNodeBase

# =========================================================
# 结算节点 (Demo 1.0)
# 职责：周目结算——展示统计数据、解锁提示
#   - 进入后显示统计面板（用时、战斗场次、承伤、销毁牌数等）
#   - next_node_id 为空 = 周目结束，返回主菜单
#   - 典型用法：Demo 1.0 最终结算画面
# =========================================================

# -------------------------
# 结算配置
# -------------------------
## 要显示的统计项（对应 CharacterStats.statistics 的 key）
## 常用 key: "battles_won", "battles_fought", "total_damage_dealt",
##           "total_damage_taken", "cards_destroyed"
@export var stats_to_show: PackedStringArray = PackedStringArray([
	"battles_won",
	"battles_fought",
	"total_damage_taken",
	"cards_destroyed",
])

## 结算标题（如"冒险结束"）
@export var settlement_title: String = "冒险结束"
## 结算副标题（如"感谢体验《法师大战克苏鲁》Demo"）
@export_multiline var settlement_subtitle: String = ""
## 解锁提示文本（如"无尽模式已解锁"）
@export var unlock_hint: String = ""
