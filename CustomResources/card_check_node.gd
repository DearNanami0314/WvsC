class_name CardCheckNode
extends ExploreNodeBase

# =========================================================
# 抽卡判定节点 (Demo 1.9-P5)
# 职责：从角色所有牌堆随机取样（不消耗牌），按规则判定成功/失败
# 规则模型：
#   - subject：比较牌的点数/花色/颜色/奇偶
#   - aggregate：任意/全部/至少X张/总和/最高/最低
#   - comparator + target_value：比较方式
#   - value_bonus_modifier：数值修正（加到点数/总和/最高/最低）
#   - count_bonus_modifier：成功张数修正（加到满足条件的张数）
# =========================================================

enum Subject { RANK, SUIT, COLOR, PARITY }
enum Comparator { GE, GT, LE, LT, EQ }
enum Aggregate { ANY, ALL, COUNT, SUM, HIGHEST, LOWEST }

@export_group("Check")
@export var title: String = "判定"
@export_multiline var prompt: String = "从牌堆中抽取一张牌进行判定。"
## 抽几张（从所有牌堆随机取样，不修改牌堆）
@export_range(1, 10) var draw_count: int = 1
@export var subject: Subject = Subject.RANK
@export var comparator: Comparator = Comparator.GE
## 数值目标：点数、奇偶（0=偶 1=奇）、总和要求等
@export var target_value: int = 10
## subject=SUIT 时使用
@export_enum("Spade", "Heart", "Club", "Diamond") var target_suit: String = "Spade"
## subject=COLOR 时使用
@export_enum("red", "black") var target_color: String = "red"

@export_group("Aggregate")
@export var aggregate: Aggregate = Aggregate.ANY
## aggregate=COUNT 时要求至少几张满足
@export var required_count: int = 1

@export_group("Modifiers")
## 数值修正的 CharacterStats.modifiers key；留空不吃修正
@export var value_bonus_modifier: String = ""
## 成功张数修正的 CharacterStats.modifiers key；留空不吃修正
@export var count_bonus_modifier: String = ""

@export_group("Flow")
@export var success_next_node: String = ""
@export var fail_next_node: String = ""
@export var on_success_effect: StatEffect = null
@export var on_fail_effect: StatEffect = null
