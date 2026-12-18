class_name EnemySkill
extends Skill

# =========================================================
# 怪物技能数据 (Demo 1.4 怪物牌型机制)
# 职责：在玩家 Skill 的基础上增加"优先级"
#   - 复用 Skill 的 pattern_type / target_type / effects / create_effects()
#   - priority 越大越先被尝试（越复杂的牌型通常配越高优先级）
#   - pattern_type = INVALID 表示"触发型"技能（不依赖牌型，如时间条到点）
# =========================================================

@export_group("Enemy Skill")
## 优先级：数值越大越优先尝试打出
@export var priority: int = 0
## 仅对单张技能生效：允许的花色（空 = 任意花色）
## 例：PackedStringArray("SPADE", "CLUB") = 只接受黑桃/草花
@export var allowed_suits: PackedStringArray = PackedStringArray()
