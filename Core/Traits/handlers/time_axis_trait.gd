class_name TimeAxisTraitHandler
extends EnemyTraitHandler
# =========================================================
# 混沌因子 (Demo 1.8-P3)
# 拥有该词条的怪物在共享时间轴上有 token
# 参数：
#   start     : token 起点（默认 12，最大 12）
#   skill_id  : 到点执行的时间轴技能
# 缺省时回退到 EnemyData.time_bar_start / time_bar_skill_id
# =========================================================


func get_axis_config() -> Dictionary:
	var data = null
	if component != null and component.has_method("get_enemy_data"):
		data = component.get_enemy_data()

	var start := int(params.get("start", -1))
	var skill_id := str(params.get("skill_id", "")).strip_edges()

	if data != null:
		if start < 0:
			start = int(data.time_bar_start)
		if skill_id.is_empty():
			skill_id = str(data.time_bar_skill_id)

	return {"start": start, "skill_id": skill_id}
