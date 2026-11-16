class_name EnvironmentData
extends Resource

# =========================================================
# 天气 / 场地配置 (Demo 1.7.3 环境系统)
# 职责：
#   - 定义一种天气或场地
#   - 提供被动数值修正与事件触发器
#   - is_default = true 表示常态（宁静 / 虚空）
# =========================================================

enum Kind { WEATHER, FIELD }

@export_group("Identity")
@export var id: String = ""
@export var kind: Kind = Kind.WEATHER
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var icon: Texture2D

@export_group("Runtime")
## 默认持续时间（完整轮/塔罗翻牌 tick）；-1 = 无限
@export var default_duration: int = 3
## 常态环境：自然结束后回到它，并且自身不参与计时
@export var is_default: bool = false

@export_group("Modifiers")
## 被动修正，JSON 字典。支持：
##   damage_multiplier_by_type: {"poison": 1.5}
##   heal_bonus / block_bonus / draw_bonus / status_stacks_bonus
@export var modifiers: Dictionary = {}

@export_group("Triggers")
@export var triggers: Array[EnvironmentTrigger] = []


func is_weather() -> bool:
	return kind == Kind.WEATHER


func is_field() -> bool:
	return kind == Kind.FIELD
