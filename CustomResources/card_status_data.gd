class_name CardStatusData
extends Resource

# =========================================================
# 卡牌状态定义 (Demo 1.8-P2)
# 职责：挂在单张 CardInstance 上的状态模板
#   - play_blocked：牌型辨识时视为不存在
#   - triggers：打出时 / 持有时触发效果
#   - duration_default：持续时间（复用 CardTransform.Duration 字符串）
# 具体实例（层数/持续时间/来源）由 CardStatusInstance 保存
# =========================================================

## 正/负面（与 StatusData.Disposition 的字符串保持一致）
enum Disposition { Positive, Negative, Neutral }
## 持有时作用范围（P2 只实现 Hand）
enum WhileHeldScope { Hand, Deck, Both }
## 重复施加行为
enum StackBehavior { Refresh, Stack }

@export_group("Basic")
@export var id: String = ""
@export var status_name: String = ""
@export_multiline var description: String = ""
@export var icon_path: String = ""

@export_group("Rules")
@export var disposition: Disposition = Disposition.Neutral
## until_discard / end_of_battle / until_rest / permanent / until_turn_end
@export var duration_default: String = "until_discard"
## 牌型辨识时当作不存在
@export var play_blocked: bool = false
## 打出该牌时，额外随机弃 1 张手牌
@export var extra_discard_on_play: bool = false
@export var while_held_scope: WhileHeldScope = WhileHeldScope.Hand
@export var stack_behavior: StackBehavior = StackBehavior.Refresh
@export var max_stacks: int = 1

@export_group("Triggers")
@export var triggers: Array[CardStatusTrigger] = []
