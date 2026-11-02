class_name CharacterSkillSlot
extends Resource

# =========================================================
# 角色技能槽位
# 职责：把"某个牌型/花色 → 某个技能"的绑定记录在角色身上，
#      而不是记录在技能身上（技能可被多个角色复用）
#   slot = PatternTypes.Type 的枚举名（PAIR/STRAIGHT/FLUSH/...）
#        或 CardData.Suit 的枚举名（SPADE/HEART/CLUB/DIAMOND）
# =========================================================

@export var slot: String = ""
@export var skill: Skill
