class_name EnemyData
extends Resource

# =========================================================
# 敌方数据 Resource (Demo 0.9)
# =========================================================

@export_group("Basic")
@export var id: String = ""
@export var enemy_name: String = ""
@export var max_hp: int = 10

@export_group("Combat")
## 威势：每回合从怪物牌堆抽的牌数（1-10）
@export_range(1, 10) var might: int = 3
## 怪物技能表（EnemySkill 资源数组；用 Array 规避加载顺序类型依赖）
@export var skills: Array = []

@export_group("Visual")
@export_multiline var description: String = ""

@export_group("Time Bar")
## 倒计时时间条机制（10→0）
## -1 = 没有时间条。正数 = 回合初值，每回合 -1，到 0 触发技能后复位
@export var time_bar_start: int = -1
## 每回合减量（默认1）
@export var time_bar_tick: int = 1
## 到 0 时触发的技能 ID（对应某个 EnemySkill.id；触发型技能 pattern_type=INVALID）
@export var time_bar_skill_id: String = ""

@export_group("Phase Two")
## Boss 二阶段机制
@export var has_phase_two: bool = false
## HP 低于此比例时触发（0.5 = 50%）
@export var phase_two_hp_ratio: float = 0.5
## 二阶段时间条增长速度
@export var phase_two_time_bar_growth: float = 0.0
