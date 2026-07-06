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
## 基础牌组（A~10 基础牌，不含 JQK 特殊牌）
@export var base_deck: Array[CardData] = []

@export_group("Skills")
## 角色专属技能（替换或附加到默认技能表）
@export var exclusive_skills: Array[Skill] = []

@export_group("Combat Params")
## 每回合抽牌数
@export var base_cards_per_turn: int = 5
## 手牌上限
@export var base_max_hand_size: int = 8
## 战斗开始时初始手牌数（首回合抽牌量）
@export var initial_hand_size: int = 5
## 初始金币
@export var base_gold: int = 0
