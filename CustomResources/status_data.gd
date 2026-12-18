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

enum DamageInteraction {
	NONE,       # 不参与伤害类型交互
	WEAKNESS,   # 弱点：受到该类型伤害时额外 +X（X = 层数）
	RESISTANCE, # 抗力：受到该类型伤害时减少 X（X = 层数，最低 0）
	IMMUNITY,   # 免疫：无视该类型伤害
}

## 同名状态存在多个实例时的通用取值方式
enum StackAggregation {
	SUM,     # 求和（原有状态默认）
	MAX,     # 取最高（弱点 / 抗力）
	UNIQUE,  # 只判断是否存在（免疫）
}

@export_group("Basic")
@export var id: String = ""
@export var status_name: String = ""
@export_multiline var description: String = ""
@export var max_stacks: int = 1
@export var stack_behavior: StackBehavior = StackBehavior.STACK
## 同名状态多实例的取值方式：Sum / Max / Unique
@export var stack_aggregation: StackAggregation = StackAggregation.SUM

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
## 伤害类型交互：弱点 / 抗力 / 免疫
@export var damage_interaction: DamageInteraction = DamageInteraction.NONE
## 默认交互伤害类型 id；实际施加时可由 apply_status 的 damage_type 覆盖
@export var damage_type_id: String = ""

@export_group("Tick Decay")
## 每次 PERIODIC 触发后层数衰减量（中毒=1，每 tick 减 1 层；0=不衰减）
## 适用于"有 PERIODIC trigger 自带衰减"的状态（如中毒）
@export var tick_decay: int = 0

@export_group("Turn Decay")
## 是否在释放者回合开始时固定 -1 层（归零则移除）
## 适用于"无独立 PERIODIC 效果但需要随回合消退"的状态
## （如易伤、活力、闪避、压力等）
## 与 tick_decay 互斥：tick_decay 走 PERIODIC 路径，此 bool 走统一衰减路径
@export var decays_caster_turn: bool = false

@export_group("Apply / Remove Effects")
@export var on_apply_effects: Array[ConfiguredEffect] = []
@export var on_remove_effects: Array[ConfiguredEffect] = []

@export_group("Extra Discard")
## 持有者打出技能时，额外随机弃 1 张手牌（层数不增加次数）
@export var extra_discard_on_skill: bool = false
## 持有者受到攻击时，额外随机弃 1 张手牌（层数不增加次数）
@export var extra_discard_on_attacked: bool = false

@export_group("Pattern Skill Penalty")
## 打出非单张牌型技能时，每层额外减少的护盾值（0=无效果）
@export var extra_block_loss_on_pattern_skill: int = 0

@export_group("Maintained / Linked")
## 是否为「维持」状态：施加者受到强力控制或单次大伤害（最大生命 1/10，向上取整）时结束
@export var is_maintained: bool = false
## 关联状态 id：本状态结束时，关联状态也一并结束
@export var linked_status_id: String = ""
## 是否属于「强力控制」：施加到拥有维持状态的单位时，打断其维持状态
@export var is_strong_control: bool = false


## 创建运行时 Status 实例
## initial_stacks: 首次施加的层数（默认1）
func create_instance(initial_stacks: int = 1, initial_duration: int = -1) -> Status:
	var inst := Status.new()
	inst.data = self
	inst.current_stacks = clampi(initial_stacks, 1, max_stacks)
	inst.remaining_turns = initial_duration
	return inst
