class_name RunConfig
extends Resource

# =========================================================
# 周目配置 (Demo 1.0)
# 职责：定义一个完整周目的配置——角色 + 节点序列
#   - 数据驱动：不同周目只需创建不同 .tres
#   - 由 RunManager.start_new_run(run_config) 加载
#   - nodes 数组持有所有 ExploreNodeBase 子类实例
#     （NarrativeNode / ChoiceNode / BattleNode 等，多态引用）
# =========================================================

# -------------------------
# 元信息
# -------------------------
## 周目唯一ID
@export var run_id: String = ""
## 周目显示名（如"荒芜村庄调查"）
@export var display_name: String = ""

# -------------------------
# 角色
# -------------------------
## 角色原型数据（如 merlin.tres）
@export var character_data: CharacterData = null

# -------------------------
# 节点序列
# -------------------------
## 周目起始节点ID
@export var start_node_id: String = ""
## 所有节点（有序，但流程连接靠各节点的 next_node_id）
## 数组类型为 ExploreNodeBase，可持有任何子类实例
@export var nodes: Array[ExploreNodeBase] = []

# -------------------------
# 周目参数
# -------------------------
## 初始金币（覆盖角色数据中的 base_gold）
@export var starting_gold: int = 0
## 牌库上限
@export var max_deck_size: int = 108


# =========================================================
# 运行时辅助方法
# =========================================================

## 按 ID 查找节点
func get_node_by_id(node_id: String) -> ExploreNodeBase:
	if node_id.is_empty():
		return null
	for node in nodes:
		if node != null and node.id == node_id:
			return node
	push_error("[RunConfig] 未找到节点: %s" % node_id)
	return null

## 节点总数
func get_node_count() -> int:
	return nodes.size()

## 起始节点
func get_start_node() -> ExploreNodeBase:
	return get_node_by_id(start_node_id)
