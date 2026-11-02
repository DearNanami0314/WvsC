class_name CampaignData
extends Resource

# =========================================================
# 剧本数据 (Demo 1.2)
# 职责：定义一个剧本——包含若干关卡，每关对应一个塔罗牌堆
#   - 数据驱动：主菜单选择剧本后，RunManager 从 CampaignData 构建 RunConfig
#   - stages 列表定义关卡顺序，每项含 stage_id / display_name / deck_path
#   - 角色数据暂固定为剧本预设（后续可扩展为剧本可选角色）
#
# 文件组织：
#   Data/Campaigns/gate_of_boundary.tres  — 界之门剧本
#   Data/Tarot/<stage_folder>/deck.tres   — 对应关卡的塔罗牌堆
# =========================================================

# -------------------------
# 身份
# -------------------------
## 剧本唯一ID（如 "gate_of_boundary"）
@export var campaign_id: String = ""

## 剧本显示名（如"界之门"）
@export var display_name: String = ""

## 剧本描述（主菜单选择界面显示）
@export_multiline var description: String = ""

# -------------------------
# 关卡列表
# -------------------------
## 关卡列表，每项为 Dictionary:
##   {
##     "stage_id": String,         # 关卡唯一ID（如 "stage1_abyss"）
##     "display_name": String,     # 关卡显示名（如"深渊低语"）
##     "deck_path": String,        # 对应 TarotDeck .tres 路径（如 "res://Data/Tarot/stage1_abyss_whispers/deck.tres"）
##     "description": String,      # 关卡描述（可选）
##  }
## 顺序即为关卡推进顺序
@export var stages: Array[Dictionary] = []

## 起始关卡ID（空=用 stages[0]）
@export var start_stage_id: String = ""

# -------------------------
# 角色
# -------------------------
## 剧本预设角色（暂固定，后续可扩展为可选）
@export var character_data: CharacterData = null

# -------------------------
# 周目参数
# -------------------------
## 初始金币（覆盖角色数据中的 base_gold）
@export var starting_gold: int = 0

## 牌库上限
@export var max_deck_size: int = 108


# =========================================================
# 公开接口
# =========================================================

## 获取关卡总数
func get_stage_count() -> int:
	return stages.size()

## 按 stage_id 获取关卡配置
func get_stage_config(stage_id: String) -> Dictionary:
	for s in stages:
		if s.get("stage_id", "") == stage_id:
			return s
	return {}

## 获取起始关卡配置
func get_start_stage_config() -> Dictionary:
	if not start_stage_id.is_empty():
		var s := get_stage_config(start_stage_id)
		if not s.is_empty():
			return s
	if not stages.is_empty():
		return stages[0]
	return {}

## 获取起始关卡 ID
func get_start_stage_id() -> String:
	var s := get_start_stage_config()
	return s.get("stage_id", "")

## 按 stage_id 获取其在 stages 中的索引
func get_stage_index(stage_id: String) -> int:
	for i in range(stages.size()):
		if stages[i].get("stage_id", "") == stage_id:
			return i
	return -1
