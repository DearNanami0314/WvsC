class_name CardSpecialData
extends Resource

# =========================================================
# 特殊牌行为数据 (Demo 0.7) — JQK/Joker 的三类行为
# 挂在 CardData.special 上（可空，普通牌为 null）
# 三类行为全部数据驱动，复用 EffectSequence(ConfiguredEffect)
# =========================================================

# 被动型触发时机：主技能之前 / 之后
enum TriggerTiming { BEFORE_PATTERN, AFTER_PATTERN }

@export_group("Passive Hold 持有型")
## 卡牌进入牌库时压入一次（通常是 ApplyStatusEffect，给玩家持续增益）
@export var hold_sequence: EffectSequence

@export_group("Passive Trigger 被动型")
## 作为非单张牌型的一部分打出时，额外触发
@export var trigger_sequence: EffectSequence
## 在主技能效果之前还是之后执行
@export var trigger_timing: TriggerTiming = TriggerTiming.AFTER_PATTERN

@export_group("Active 主动型")
## 作为单张打出时提供的可选替代技能
@export var active_sequence: EffectSequence
## 二选一弹窗文案
@export var active_choice_title: String = "选择技能"
@export var active_label: String = "使用特殊技能"
@export var normal_label: String = "使用普通技能"


func has_hold() -> bool:
	return hold_sequence != null and not hold_sequence.is_empty()

func has_trigger() -> bool:
	return trigger_sequence != null and not trigger_sequence.is_empty()

func has_active() -> bool:
	return active_sequence != null and not active_sequence.is_empty()