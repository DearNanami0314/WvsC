class_name RunState
extends RefCounted

# =========================================================
# 周目运行时状态 (Demo 1.0)
# 职责：跟踪当前周目的流程进度——当前节点、已访问节点
#   - 由 RunManager 持有，跨场景持久（RefCounted，不随场景销毁）
#   - 流程推进：advance_to(node_id) → 更新 current_node_id
#   - 节点查找：get_current_node() / get_node_by_id(id)
#   - 存档：export_save() / load_from_save()
#
# 与 RunConfig 的关系：
#   RunConfig (.tres) = 周目静态配置（节点序列、角色原型）
#   RunState (运行时) = 周目当前进度（走到哪个节点了）
# =========================================================

# -------------------------
# 周目配置
# -------------------------
## 周目配置（引用 RunConfig .tres）
var run_config: RunConfig = null

# -------------------------
# 流程进度
# -------------------------
## 当前所在节点ID
var current_node_id: String = ""
## 已访问过的节点ID列表（用于存档恢复/调试）
var visited_node_ids: Array[String] = []

# -------------------------
# 随机种子
# -------------------------
## 周目随机种子（未来随机拼接地图用，Demo 1.0 线性流程暂不用）
var run_seed: int = 0
## RNG 实例（基于 run_seed 初始化）
var rng: RandomNumberGenerator = null


# =========================================================
# 初始化
# =========================================================

## 从 RunConfig 初始化新周目
func init(config: RunConfig) -> void:
	if config == null:
		push_error("[RunState] init: config 为空")
		return
	run_config = config
	current_node_id = config.start_node_id
	visited_node_ids.clear()
	# 初始化 RNG
	run_seed = config.run_id.hash() if not config.run_id.is_empty() else randi()
	rng = RandomNumberGenerator.new()
	rng.seed = run_seed
	Log.d("[RunState] 周目初始化: %s (起点=%s, 节点数=%d, seed=%d)" % [
		config.display_name, current_node_id, config.get_node_count(), run_seed
	])


## 从存档恢复
func load_from_save(save_data: Dictionary) -> void:
	current_node_id = save_data.get("current_node_id", "")
	# JSON 反序列化返回 Array，需要逐个转换到 Array[String]
	visited_node_ids.clear()
	for id in save_data.get("visited_node_ids", []):
		visited_node_ids.append(str(id))
	run_seed = save_data.get("run_seed", 0)
	rng = RandomNumberGenerator.new()
	rng.seed = run_seed
	Log.d("[RunState] 从存档恢复: 当前节点=%s, 已访问=%d" % [
		current_node_id, visited_node_ids.size()
	])


## 导出存档数据
func export_save() -> Dictionary:
	return {
		"current_node_id": current_node_id,
		"visited_node_ids": visited_node_ids,
		"run_seed": run_seed,
		"run_config_id": run_config.run_id if run_config else "",
	}


# =========================================================
# 节点查询
# =========================================================

## 按 ID 查找节点
func get_node_by_id(node_id: String) -> ExploreNodeBase:
	if run_config == null:
		push_error("[RunState] run_config 为空，无法查找节点")
		return null
	return run_config.get_node_by_id(node_id)

## 获取当前节点
func get_current_node() -> ExploreNodeBase:
	return get_node_by_id(current_node_id)

## 是否还有当前节点（current_node_id 为空 = 周目结束）
func has_current_node() -> bool:
	return not current_node_id.is_empty()


# =========================================================
# 流程推进
# =========================================================

## 前进到指定节点
func advance_to(node_id: String) -> void:
	# 记录已访问
	if not current_node_id.is_empty():
		visited_node_ids.append(current_node_id)
	current_node_id = node_id
	Log.d("[RunState] 前进到节点: %s (已访问总数=%d)" % [node_id, visited_node_ids.size()])


## 周目是否完成（current_node_id 为空 = 无后续节点 = 完成）
func is_complete() -> bool:
	return current_node_id.is_empty()


## 是否已访问过指定节点
func has_visited(node_id: String) -> bool:
	return node_id in visited_node_ids
