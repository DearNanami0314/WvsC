class_name DamageInteractionTraitHandler
extends EnemyTraitHandler

# =========================================================
# 弱点 / 抗力 / 免疫（被动）
# 不再施加状态，直接通过词条提供伤害交互：
#   weakness  -> 受到指定类型伤害 +N
#   resistance-> 受到指定类型伤害 -N
#   immunity  -> 免疫指定类型伤害（physical = 所有物理类型）
# 参数：
#   damage_type：10 种伤害类型之一，或 physical（斩击/穿刺/钝击）
#   amount：弱点和抗力的数值（免疫忽略）
# =========================================================


func get_damage_interaction(damage_type: String) -> Dictionary:
	var kind := _kind()
	if kind.is_empty():
		return {}
	if not _matches(damage_type):
		return {}
	var amount := 1 if kind == "immunity" else maxi(int(params.get("amount", 1)), 1)
	match kind:
		"weakness":
			return {"weakness": amount, "resistance": 0, "immunity": false}
		"resistance":
			return {"weakness": 0, "resistance": amount, "immunity": false}
		"immunity":
			return {"weakness": 0, "resistance": 0, "immunity": true}
	return {}


func _matches(damage_type: String) -> bool:
	var configured := str(params.get("damage_type", "")).strip_edges().to_lower()
	if configured.is_empty():
		return false
	var incoming := DamageTypes.normalize(damage_type)
	if configured == "physical":
		return DamageTypes.is_physical(incoming)
	var configured_norm := DamageTypes.normalize(configured)
	return configured_norm == incoming


func _kind() -> String:
	var id := str(data.id)
	if id in ["weakness", "resistance", "immunity"]:
		return id
	return ""


func get_label() -> String:
	var damage_type := str(params.get("damage_type", "")).strip_edges()
	var type_name := DamageTypes.display_name(damage_type) if not damage_type.is_empty() else "?"
	match str(data.id):
		"weakness":
			return "弱点 %d 点 %s" % [int(params.get("amount", 1)), type_name]
		"resistance":
			return "抗力 %d 点 %s" % [int(params.get("amount", 1)), type_name]
		"immunity":
			return "免疫 %s" % type_name
	return data.trait_name
