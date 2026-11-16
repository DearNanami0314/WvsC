class_name EnvironmentLibrary
extends RefCounted

# =========================================================
# 天气 / 场地查询 (Demo 1.7.3)
# 职责：按 id 取 EnvironmentData；按 kind 取常态环境
# =========================================================

const _REGISTRY := preload("res://Generated/environment_registry.gd")


static func get_entry(id: String) -> EnvironmentData:
	if id.is_empty():
		return null
	var e = _REGISTRY.get_entry(id)
	return e if e is EnvironmentData else null


static func all() -> Array:
	return _REGISTRY.all_values()


static func get_default(kind: int) -> EnvironmentData:
	for e in _REGISTRY.all_values():
		if e is EnvironmentData and e.is_default and e.kind == kind:
			return e
	return null


static func default_id(kind: int) -> String:
	var d := get_default(kind)
	return d.id if d != null else ""
