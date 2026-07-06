class_name StatusData
extends Resource

# =========================================================
# 状态数据 Resource (Demo 0.7)
# 职责：策划在编辑器中配置的状态模板
# 运行时通过 create_instance() 创建 Status 实例
# =========================================================

enum StackBehavior {
	REFRESH,  # 重新施加：刷新 duration，层数不变
	STACK,    # 重新施加：叠加层数(钳制到 max)，刷新 duration
}

enum Disposition {
	POSITIVE,  # 正面状态（增益）
	NEGATIVE,  # 负面状态（减益）
	NEUTRAL,   # 中性状态（标记/机制性）
}

@export_group("Basic")
@export var id: String = ""
@export var status_name: String = ""
@export_multiline var description: String = ""
@export var max_stacks: int = 1
@export var default_duration: int = 0
@export var stack_behavior: StackBehavior = StackBehavior.STACK

@export_group("Classification")
## 状态倾向：正面/负面/中性
@export var disposition: Disposition = Disposition.NEUTRAL
## 是否可被驱散效果移除
@export var dispellable: bool = true

@export_group("Triggers")
@export var triggers: Array[StatusTrigger] = []

@export_group("Damage Modification")
## 每层减免的伤害值（如阿瓦隆庇护: 受伤害-1）
@export var flat_damage_reduction: int = 0

@export_group("Tick Decay")
## 每次 PERIODIC 触发后层数衰减量（中毒=1，每 tick 减 1 层；0=不衰减）
@export var tick_decay: int = 0

@export_group("Apply / Remove Effects")
@export var on_apply_effects: Array[ConfiguredEffect] = []
@export var on_remove_effects: Array[ConfiguredEffect] = []


## 创建运行时 Status 实例
## initial_stacks: 首次施加的层数（默认1）
func create_instance(initial_stacks: int = 1) -> Status:
	var inst := Status.new()
	inst.data = self
	inst.current_stacks = clampi(initial_stacks, 1, max_stacks)
	inst.remaining_duration = default_duration
	return inst
