class_name CardCheckNode
extends ExploreNodeBase

# =========================================================
# 抽卡判定节点 (Demo 1.0 预留，暂不实现)
# 职责：从牌堆抽牌判定——根据抽出的牌的点数/花色判定成功/失败
#   - 典型用法：开锁检定（抽特定花色）、感知检定（抽大牌）
#   - Demo 1.0 策划案中无此节点，但架构预留
# =========================================================

# -------------------------
# 判定参数
# -------------------------
## 抽牌张数
@export var draw_count: int = 1
## 成功规则（如 "highest >= 10" / "any_heart" / "pair"）
@export var success_rule: String = "highest >= 10"
## 成功规则的目标值（配合 success_rule 使用）
@export var success_threshold: int = 10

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
