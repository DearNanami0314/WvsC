class_name CardStatusTrigger
extends Resource

# =========================================================
# 卡牌状态触发器 (Demo 1.8-P2)
# 职责：描述卡牌状态在什么时机执行哪些效果
#   - Play：打出这张牌时（默认在牌型技能之前）
#   - Held：这张牌在手中时（由 CardStatusService 重算）
#   - Draw / Discard：预留
# =========================================================

enum Event { Play, Held, Draw, Discard }
enum Timing { Before, After }

@export_group("Trigger")
@export var event: Event = Event.Play
@export var condition: String = ""
@export var timing: Timing = Timing.Before

@export_group("Effects")
@export var effects: Array[ConfiguredEffect] = []
