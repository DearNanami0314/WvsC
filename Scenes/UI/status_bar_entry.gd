class_name StatusBarEntry
extends Resource

# =========================================================
# StatusBarUI 检查器调试用的单条状态条目
# 只在编辑器里配合 @tool 预览 UI 用，运行时不参与
# =========================================================

@export_enum(
	"block", "avalon_protection", "berserk", "divine_shield",
	"fraying", "poison", "pressure", "strength", "suppress",
	"thorns", "vigor", "vulnerable"
) var status_id: String = "poison"

@export_range(0, 999, 1) var stacks: int = 1