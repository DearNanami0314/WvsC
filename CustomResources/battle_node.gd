class_name BattleNode
extends ExploreNodeBase

# =========================================================
# 战斗节点 (Demo 1.0)
# 职责：触发一场战斗——引用 BattleConfig，定义胜利/失败去向 + 奖励
#   - 战斗配置由 battle_config: BattleConfig 引用（已有 .tres 体系）
#   - 胜利后跳转 victory_next_node，发放奖励
#   - 失败后跳转 defeat_next_node（空 = Game Over）
#   - 典型用法：教学战斗、精英战、BOSS战
#
# 与 BattleController 的衔接：
#   RunManager 在进入此节点时 change_scene 到 battle.tscn
#   BattleController._ready() 从 RunManager 读取注入的 battle_config
#   战斗结束后 VictoryScreen 调 RunManager.on_battle_resolved()
# =========================================================

# -------------------------
# 战斗配置
# -------------------------
## 此节点的战斗配置（引用现有 BattleConfig .tres）
@export var battle_config: BattleConfig = null

# -------------------------
# 流程跳转
# -------------------------
## 胜利后跳转的节点ID
@export var victory_next_node: String = ""
## 失败后跳转的节点ID（空 = 周目失败）
@export var defeat_next_node: String = ""

# -------------------------
# 奖励
# -------------------------
## 金币奖励（固定值，覆盖 battle_config 的随机范围）
@export var rewards_gold: int = 0
## 固定卡牌奖励（胜利后加入牌库）
@export var rewards_cards: Array[CardData] = []
## 随机卡牌奖励池（从中选 1 张加入牌库，空池=不选）
@export var rewards_random_card_pool: Array[CardData] = []
