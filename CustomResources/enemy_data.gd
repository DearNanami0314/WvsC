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
@export var base_damage: int = 2
@export var ai_attack_weight: int = 3
@export var ai_defend_weight: int = 1

@export_group("Visual")
@export_multiline var description: String = ""

@export_group("Time Bar")
## 倒计时时间条机制（10→0）
## -1 = 没有时间条。正数 = 回合初值，每回合 -1，到 0 触发技能后复位
@export var time_bar_start: int = -1
## 每回合减量（默认1）
@export var time_bar_tick: int = 1
## 到 0 时触发的技能 ID
@export var time_bar_skill_id: String = ""

@export_group("Corrosion")
## 施加腐蚀的间隔回合数（0=不会腐蚀）
@export var corrosion_interval: int = 0
## 每次施加的腐蚀层数
@export var corrosion_amount: int = 1

@export_group("Phase Two")
## Boss 二阶段机制
@export var has_phase_two: bool = false
## HP 低于此比例时触发（0.5 = 50%）
@export var phase_two_hp_ratio: float = 0.5
## 二阶段时间条增长速度
@export var phase_two_time_bar_growth: float = 0.0
