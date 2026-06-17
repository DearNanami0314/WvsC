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
