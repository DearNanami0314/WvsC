class_name RewardEntryData
extends Resource

# =========================================================
# 奖励条目 (Demo 1.8-P4)
# 一个档案由若干条目组成：金币 / 卡牌 / 技能 / BUFF
# 支持固定、类型随机、全局随机三种掉落
# =========================================================

enum Kind { Gold, Card, Skill, Buff }
enum Mode { Fixed, TypeRandom, GlobalRandom }

@export_group("Reward")
@export var kind: Kind = Kind.Card
@export var mode: Mode = Mode.TypeRandom

@export_group("Fixed")
## FIXED：具体卡/技能/BUFF id
@export var ref_id: String = ""

@export_group("Random")
## 明确池 id；留空时按 kind + 怪物分类推导
@export var pool_id: String = ""
## 生成几个候选（0 = 直接发放，不做选择）
@export var choice_count: int = 0
## 最终获得几个（choice_count > 0 时通常为 1）
@export var pick_count: int = 1
## 是否允许跳过
@export var skippable: bool = true

@export_group("Gold")
@export var gold_min: int = 0
@export var gold_max: int = 0
