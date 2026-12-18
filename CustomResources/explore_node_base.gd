class_name ExploreNodeBase
extends Resource

# =========================================================
# 探索节点基类 (Demo 1.0)
# 职责：所有探索节点的公共字段
#   - 子类：NarrativeNode / ChoiceNode / BattleNode / ShopNode /
#           SettlementNode / DiceCheckNode / CardCheckNode
#   - 子类通过 @export 添加各自特有字段，不在此基类中放所有字段
#
# 设计依据：DeepSeek 讨论结论——继承优于单类+枚举
#   - 类型安全：子类只有自己需要的字段
#   - 编辑器防呆：检查器只显示对应类型的字段
#   - 开闭原则：新增节点类型不影响现有类型
# =========================================================

# -------------------------
# 节点身份
# -------------------------
## 节点唯一ID（用于流程跳转引用）
@export var id: String = ""
## 节点显示名（UI 标题用）
@export var display_name: String = ""
## 节点描述（UI 副标题/提示用）
@export_multiline var description: String = ""

# -------------------------
# 流程
# -------------------------
## 默认后继节点ID（线性推进用）
## - NarrativeNode/ShopNode/SettlementNode 用此字段
## - ChoiceNode 用 option.next_node_id（空时回退到此）
## - BattleNode 用 victory_next_node / defeat_next_node
@export var next_node_id: String = ""

# -------------------------
# 视觉
# -------------------------
## 节点背景图（探索场景显示在面板后方）
@export var background: Texture2D = null

# -------------------------
# 效果
# -------------------------
## 进入节点时自动执行的 StatEffect
@export var on_enter_effect: StatEffect = null
## 离开节点时自动执行的 StatEffect
@export var on_exit_effect: StatEffect = null

# -------------------------
# 完成效果
# -------------------------
## 节点完成时执行的效果（在分支判断之前；用于写 flag / 结算效果）
@export var on_complete_effects: Array[ConfiguredEffect] = []

# -------------------------
# 固定四分支（前驱路由）
# -------------------------
## branchN_flag 为空 = 无条件分支；target 为空 = 不使用该分支
@export var branch1_flag: String = ""
@export var branch1_op: String = ">="
@export var branch1_value: int = 1
@export var branch1_target: String = ""

@export var branch2_flag: String = ""
@export var branch2_op: String = ">="
@export var branch2_value: int = 1
@export var branch2_target: String = ""

@export var branch3_flag: String = ""
@export var branch3_op: String = ">="
@export var branch3_value: int = 1
@export var branch3_target: String = ""

@export var branch4_flag: String = ""
@export var branch4_op: String = ">="
@export var branch4_value: int = 1
@export var branch4_target: String = ""


func get_branch_target(index: int) -> String:
	match index:
		1:
			return branch1_target
		2:
			return branch2_target
		3:
			return branch3_target
		4:
			return branch4_target
		_:
			return ""


func get_branch_flag(index: int) -> String:
	match index:
		1:
			return branch1_flag
		2:
			return branch2_flag
		3:
			return branch3_flag
		4:
			return branch4_flag
		_:
			return ""


func get_branch_op(index: int) -> String:
	match index:
		1:
			return branch1_op
		2:
			return branch2_op
		3:
			return branch3_op
		4:
			return branch4_op
		_:
			return ">="


func get_branch_value(index: int) -> int:
	match index:
		1:
			return branch1_value
		2:
			return branch2_value
		3:
			return branch3_value
		4:
			return branch4_value
		_:
			return 1


# =========================================================
# 公开接口
# =========================================================

## 是否有进入效果
func has_enter_effect() -> bool:
	return on_enter_effect != null and not on_enter_effect.is_empty()

## 是否有离开效果
func has_exit_effect() -> bool:
	return on_exit_effect != null and not on_exit_effect.is_empty()
