class_name BattleBuffData
extends Resource

# =========================================================
# 战斗 BUFF (Demo 1.8-P4)
# 持续 N 场战斗；以“开场状态”为主
# =========================================================

@export var id: String = ""
@export var buff_name: String = ""
@export_multiline var description: String = ""
@export var icon_path: String = ""

@export_group("Duration")
## 持续几场战斗
@export var duration_battles: int = 1

@export_group("Battle Start")
## 每场战斗开始时施加的状态：[{"status_id":"strength","stacks":1}, ...]
@export var pre_battle_statuses: Array = []

@export_group("Modifiers")
## 持续期间修改的角色属性：{"cards_per_turn":1,"max_hand_size":1}
@export var modifiers: Dictionary = {}
