class_name RewardPoolData
extends Resource

# =========================================================
# 奖励池 (Demo 1.8-P4)
# 卡牌/技能/BUFF 的筛选器 + 稀有度权重；不复制内容
# =========================================================

enum Kind { Card, Skill, Buff }

@export var id: String = ""
@export var kind: Kind = Kind.Card

@export_group("Filters")
## 包含标签（空 = 不限）；卡牌用 tags
@export var include_tags: PackedStringArray = PackedStringArray()
## 排除标签
@export var exclude_tags: PackedStringArray = PackedStringArray()
## 稀有度权重：Common:50|Uncommon:35|Rare:13|Legendary:2
@export var rarity_weights: String = ""
## 是否包含普通牌 A~10
@export var include_normal: bool = false
## 显式 id 列表（非空时只用这些）
@export var explicit_ids: PackedStringArray = PackedStringArray()
