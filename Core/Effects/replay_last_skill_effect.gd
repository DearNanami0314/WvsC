class_name ReplayLastSkillEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 回响：复现上一次打出的牌型所触发的技能（含单张），使用原目标
# 依赖：BattleLog 中最近一条 "skill_used"（SkillResolver 记录，含 skill / targets）
# 防递归：_replay_depth 上限 2
# =========================================================


func execute(context: Dictionary) -> void:
	var stack := ControlFlowUtil.get_stack(context)
	if stack == null:
		_append_log("回响跳过：无 effect_stack", "SYSTEM")
		return

	var depth := int(context.get("_replay_depth", 0))
	if depth >= 2:
		_append_log("回响嵌套过深，跳过", "SYSTEM")
		return

	var log := BattleQuery.battle_log_of(context)
	if log == null:
		_append_log("回响跳过：无 battle_log", "SYSTEM")
		return

	var rec := log.last_entry("skill_used")
	if rec.is_empty():
		_append_log("回响跳过：没有可复现的技能", "SYSTEM")
		return

	var p: Dictionary = rec.get("params", {})
	var skill = p.get("skill")
	if skill == null or not (skill is Skill):
		skill = _find_skill(str(p.get("skill_name", "")))
	if skill == null:
		_append_log("回响跳过：找不到技能资源", "SYSTEM")
		return

	var replay_targets: Array = p.get("targets", [])
	if replay_targets.is_empty():
		replay_targets = context.get("targets", [])

	var effects: Array = skill.create_effects()
	if effects.is_empty():
		_append_log("回响跳过：技能无效果", "SYSTEM")
		return

	var child := context.duplicate()
	child["targets"] = replay_targets
	child["_replay_depth"] = depth + 1

	ControlFlowUtil.push_reversed(stack, effects, child)
	_append_log("回响：复现技能 %s（%d 个效果）" % [str(skill.skill_name), effects.size()], "SKILL")


func _find_skill(name: String):
	for s in SkillLibrary.all():
		if s is Skill and (s.skill_name == name or s.id == name):
			return s
	return null
