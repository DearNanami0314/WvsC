class_name DiceCheckNode
extends ExploreNodeBase

# =========================================================
# 骰子判定节点 (Demo 1.0 预留，暂不实现)
# 职责：投骰子判定——成功/失败分别跳转不同节点
#   - 典型用法：潜行检定、力量检定
#   - Demo 1.0 策划案中无此节点，但架构预留
# =========================================================

# -------------------------
# 判定参数
# -------------------------
## 骰子目标值（投出的随机数 + 修正 >= 此值则成功）
@export var dice_difficulty: int = 10
## 骰子面数（D20）
@export var dice_sides: int = 20
## 加骰修正对应的 modifier key（如 "luck" / "stealth"）
@export var luck_modifier_key: String = ""

# -------------------------
# 流程跳转
# -------------------------
## 成功后跳转的节点ID
@export var success_next_node: String = ""
## 失败后跳转的节点ID
@export var fail_next_node: String = ""

# -------------------------
# 效果
# -------------------------
## 成功时执行的 StatEffect
@export var on_success_effect: StatEffect = null
## 失败时执行的 StatEffect
@export var on_fail_effect: StatEffect = null
