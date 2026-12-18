class_name RewardProfileData
extends Resource

# =========================================================
# 奖励档案 (Demo 1.8-P4)
# 由塔罗牌引用：恶魔必出卡、死神必出 BUFF+卡、世界必出技能
# =========================================================

@export var id: String = ""
@export var display_name: String = ""
@export_multiline var description: String = ""

@export var entries: Array[RewardEntryData] = []
