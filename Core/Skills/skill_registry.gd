class_name SkillLibrary
extends RefCounted

# =========================================================
# 技能库 (Demo 1.0 存档系统)
# 职责：通过 id 查找 Skill (.tres) 资源
#   - 存档时技能序列化为 [{id}]，反序列化时通过本类查回原始 .tres
#   - 注册表由 addons/csv_tres 自动生成（res://Generated/skill_registry.gd）
#     ★ 新增技能只需建 .tres + 重新生成注册表，无需手改本文件
# =========================================================

const _REGISTRY := preload("res://Generated/skill_registry.gd")


## 根据 id 查找 Skill 资源；未找到返回 null
static func get_skill_by_id(skill_id: String) -> Skill:
	if skill_id.is_empty():
		return null
	var s = _REGISTRY.get_entry(skill_id)
	if s is Skill:
		return s
	push_warning("[SkillLibrary] 未找到技能 id: %s" % skill_id)
	return null


## 全部技能（含未占默认槽位的技能，如 淘汰之刃）
static func all() -> Array:
	return _REGISTRY.all_values()
