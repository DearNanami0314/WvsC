extends RefCounted

# =========================================================
# 全局节点索引 (Demo 1.9-P6)
# 职责：id → 节点 .tres 路径，懒加载并缓存
# 生成物：Generated/node_index.gd（扫描 Data/Tarot/*/nodes/）
# =========================================================

const INDEX := preload("res://Generated/node_index.gd")

static var _cache: Dictionary = {}


static func has(id: String) -> bool:
	return not str(INDEX.PATHS.get(id, "")).is_empty()


static func all_ids() -> Array:
	return INDEX.PATHS.keys()


static func load_node(id: String) -> ExploreNodeBase:
	if id.is_empty():
		return null
	if _cache.has(id):
		return _cache[id]
	var path := str(INDEX.PATHS.get(id, ""))
	if path.is_empty():
		_cache[id] = null
		return null
	var res = load(path)
	var node: ExploreNodeBase = res if res is ExploreNodeBase else null
	_cache[id] = node
	return node


static func clear_cache() -> void:
	_cache.clear()
