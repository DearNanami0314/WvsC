class_name StatusTrigger
extends Resource

# =========================================================
# 状态触发器 Resource (Demo 0.7)
# 职责：描述状态中单个触发器的触发条件和效果列表
# 三种触发类型：PERIODIC(周期性)、REACTIVE(反应性)、MANUAL(手动)
# =========================================================

enum TriggerType {
	PERIODIC,   # 周期性：StatusComponent 按 event_name 遍历执行
	REACTIVE,   # 反应性：连接 Events 信号，事件发生时执行
	MANUAL,     # 手动：外部代码通过 trigger_id 调用
}

@export_group("Trigger Type")
@export var trigger_type: TriggerType = TriggerType.PERIODIC

@export_group("Trigger Key")
## PERIODIC: 事件名如 "turn_start"、"draw_phase"
@export var event_name: String = ""
## REACTIVE: 信号名如 "damage_dealt"、"heal_applied"
@export var signal_name: String = ""
## MANUAL: 手动触发 ID 如 "detonate"、"consume"
@export var trigger_id: String = ""

@export_group("Condition")
## 最小层数：当前 stacks < 此值时不触发
@export var min_stacks: int = 0
## 周期/反应效果是否按层数重复触发（false 时只触发一次，由效果用 status_stacks 自行缩放）
@export var scale_with_stacks: bool = true

@export_group("Effects")
## 触发后执行的效果列表
@export var effects: Array[ConfiguredEffect] = []
