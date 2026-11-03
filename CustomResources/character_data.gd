class_name CharacterData
extends Resource

# =========================================================
# 角色数据 Resource (Demo 0.95)
# 职责：定义一个可操控角色的完整初始配置
#   - 作为角色原型，新游戏时赋值给 CharacterStats 实例
#   - 双王的"唯一性"通过结构约束（单槽位）而非运行时校验
#   - 战斗初始化时通过 build_character_deck() 构建完整牌组
# =========================================================

@export_group("Basic")
@export var id: String = ""
@export var display_name: String = ""
@export var base_hp: int = 60

@export_group("Deck")
## 大王槽位 — 唯一，结构约束
@export var big_joker: CardData
## 小王槽位 — 唯一，结构约束
@export var little_joker: CardData
## 初始牌组（由角色决定带哪些牌，含普通牌与特殊牌；大小王仍走独立槽位）
@export var starting_deck: Array[CardData] = []

@export_group("Skills")
## 初始技能：槽位 → 技能（槽位名 = PatternTypes.Type / CardData.Suit 的枚举名）
## 技能本身不记录"属于哪个角色"，复用关系完全由这里决定
@export var skill_slots: Array[CharacterSkillSlot] = []

@export_group("Combat Params")
## 每回合抽牌数
@export var base_cards_per_turn: int = 5
## 手牌上限
@export var base_max_hand_size: int = 8
## 战斗开始时初始手牌数（首回合抽牌量）
@export var initial_hand_size: int = 5
## 弃牌保留数（回合结束时允许保留、不被弃掉的牌数）
@export var discard_retain: int = 0
## 初始金币
@export var base_gold: int = 0


## 槽位 → 技能（供 SkillResolver 构建"牌型/花色 → 技能"表）
func get_skill_slot_map() -> Dictionary:
	var out := {}
	for s in skill_slots:
		if s != null and s.slot != "" and s.skill != null:
			out[s.slot] = s.skill
	return out
