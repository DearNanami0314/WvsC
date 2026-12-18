class_name CommandProcessor
extends RefCounted

const PhaseScript := preload("res://Core/Turn/phase.gd")
const COMPANION_SERVICE := preload("res://Core/Companions/companion_service.gd")

# 状态 preload 列表（替代 DirAccess 扫描，确保 exe 中也能工作）
const STATUS_PRELOAD_LIST: Array = [
	preload("res://Data/Statuses/thorns.tres"),
	preload("res://Data/Statuses/poison.tres"),
	preload("res://Data/Statuses/berserk.tres"),
	preload("res://Data/Statuses/avalon_protection.tres"),
	preload("res://Data/Statuses/pressure.tres"),
	preload("res://Data/Statuses/suppress.tres"),
	preload("res://Data/Statuses/fraying.tres"),
	preload("res://Data/Statuses/strength.tres"),
	preload("res://Data/Statuses/vigor.tres"),
	preload("res://Data/Statuses/vulnerable.tres"),
	preload("res://Data/Statuses/divine_shield.tres"),
]

# =========================================================
# 控制台指令处理器
# 职责：解析文本指令，通过 BattleController 执行
# 支持指令（不区分大小写）：
#   Kill <目标id>                          — 击杀目标
#   Skill <技能名或id> [目标id]            — 发动技能（单体对敌技能必须给目标id）
#   LearnSkill <槽位> <技能id>              — 把技能装到指定槽位（PAIR/FLUSH/SPADE/...）
#   Companion <随从id>                     — 获得随从（受上限限制）
#   Effect <效果名> <参数...> [目标id]      — 施加效果
#   Status_on <状态名> <目标id> [层数]      — 施加状态
#   Status_off <状态名> <目标id>            — 解除状态
#   Status_trigger <状态名> <目标id>        — 结算状态
#   Victory                                — 直接战斗胜利
#
# 目标id：Player/Merlin/Self → 玩家 | Enemy_0/0 → 敌人
# =========================================================

# 效果名 → 脚本路径映射
const EFFECT_SCRIPTS := {
	"damage": "res://Core/Effects/damage_effect.gd",
	"draw": "res://Core/Effects/draw_effect.gd",
	"apply_status": "res://Core/Effects/apply_status_effect.gd",
	"discard": "res://Core/Effects/discard_effect.gd",
	"scry": "res://Core/Effects/scry_effect.gd",
}


## 主入口：解析并执行指令，返回结果文本
static func execute(text: String, context: Node) -> String:
	var parts: PackedStringArray = text.strip_edges().split(" ", false)
	if parts.size() == 0:
		return ""

	var cmd: String = parts[0].to_lower()
	match cmd:
		"kill":
			return _cmd_kill(parts, context)
		"skill":
			return _cmd_skill(parts, context)
		"learnskill", "learn_skill":
			return _cmd_learn_skill(parts, context)
		"companion", "give_companion":
			return _cmd_companion(parts, context)
		"effect":
			return _cmd_effect(parts, context)
		"status_on":
			return _cmd_status_on(parts, context)
		"status_off":
			return _cmd_status_off(parts, context)
		"status_trigger":
			return _cmd_status_trigger(parts, context)
		"victory":
			return _cmd_victory(context)
		_:
			return "[Cmd] 未知指令: %s（支持: Kill/Skill/LearnSkill/Companion/Effect/Status_on/Status_off/Status_trigger/Victory）" % cmd


# =========================================================
# 指令实现
# =========================================================

## Kill <目标id>
static func _cmd_kill(parts: PackedStringArray, context: Node) -> String:
	if parts.size() < 2:
		return "[Cmd] 用法: Kill <目标id>"
	var target := _find_target(parts[1], context)
	if target == null:
		return "[Cmd] 找不到目标: %s" % parts[1]

	var life := _find_component(target, "LifeComponent")
	if life == null:
		return "[Cmd] 目标无生命组件: %s" % parts[1]

	# 用 take_damage 造成致命伤害，自然触发死亡信号链
	var current_hp: int = int(life.get("current_hp"))
	if current_hp <= 0:
		return "[Cmd] 目标已死亡: %s" % parts[1]
	life.call("take_damage", current_hp, "cmd_kill")
	return "[Cmd] 已击杀: %s" % parts[1]


## LearnSkill <槽位> <技能id>
static func _cmd_learn_skill(parts: PackedStringArray, context: Node) -> String:
	if parts.size() < 3:
		return "[Cmd] 用法: LearnSkill <槽位> <技能id>（槽位如 PAIR/FLUSH/SPADE）"

	var slot: String = parts[1]
	var skill_id: String = parts[2]
	var player_ctrl: Node = context.get("player_controller")
	if player_ctrl == null:
		return "[Cmd] 无 player_controller"
	var resolver = player_ctrl.get("skill_resolver")
	if resolver == null:
		return "[Cmd] 无 skill_resolver"

	var skill: Resource = resolver.call("find_skill_by_name", skill_id)
	if skill == null:
		return "[Cmd] 找不到技能: %s" % skill_id

	var stats = context.get("character_stats")
	if stats == null or not stats.has_method("set_skill_slot"):
		return "[Cmd] 无 character_stats"
	if not stats.set_skill_slot(slot, skill):
		return "[Cmd] 装配失败: %s → %s" % [skill_id, slot]

	# 立即刷新本场战斗的技能表
	resolver.call("configure", stats.skill_slots)
	return "[Cmd] 已学习: %s → %s" % [skill_id, slot.to_upper()]


## Companion <随从id>
static func _cmd_companion(parts: PackedStringArray, context: Node) -> String:
	if parts.size() < 2:
		return "[Cmd] 用法: Companion <随从id>（如 village_guard）"
	var stats = context.get("character_stats")
	var result: Dictionary = COMPANION_SERVICE.grant(stats, parts[1])
	return "[Cmd] %s" % str(result.get("message", ""))


## Skill <技能名> [目标id]
static func _cmd_skill(parts: PackedStringArray, context: Node) -> String:
	if parts.size() < 2:
		return "[Cmd] 用法: Skill <技能名> [目标id]"

	var skill_name: String = parts[1]
	var player_ctrl: Node = context.get("player_controller")
	if player_ctrl == null:
		return "[Cmd] 无 player_controller"

	var resolver = player_ctrl.get("skill_resolver")
	if resolver == null:
		return "[Cmd] 无 skill_resolver"

	var skill: Resource = resolver.call("find_skill_by_name", skill_name)
	if skill == null:
		return "[Cmd] 找不到技能: %s" % skill_name

	# 单体对敌技能必须指定目标（命令后接对象 id）
	var target_type: String = str(skill.call("get_target_type_key"))
	if target_type == "single_enemy" and parts.size() < 3:
		return "[Cmd] 用法: Skill %s <目标id>（单体对敌技能必须指定目标，如 Enemy_0）" % skill_name

	# 构建目标上下文
	var target_context: Dictionary = {}
	if parts.size() >= 3:
		var target := _find_target(parts[2], context)
		if target == null:
			return "[Cmd] 找不到目标: %s" % parts[2]
		target_context["enemy_target"] = target
		target_context["enemy_targets"] = [target]

	# 创建效果并压栈
	var effects: Array = skill.call("create_effects")
	if effects.is_empty():
		return "[Cmd] 技能无效果: %s" % skill_name

	var stack = resolver.get("effect_stack")
	var resolve_context: Dictionary = {
		"source": "cmd_skill",
		"player_controller": player_ctrl,
		"deck_manager": player_ctrl.get("deck_manager"),
		"character_stats": player_ctrl.get("character_stats"),
		"targets": _resolve_skill_targets(skill, target_context, context),
		"source_node": player_ctrl,
		"caster_side": PhaseScript.Side.PLAYER,
	}

	# 逆序压栈
	for i in range(effects.size() - 1, -1, -1):
		stack.call("push", effects[i], resolve_context)
	stack.call("resolve_all")
	return "[Cmd] 已发动技能: %s" % skill_name


## Effect <效果名> <参数...> [目标id]
static func _cmd_effect(parts: PackedStringArray, context: Node) -> String:
	if parts.size() < 3:
		return "[Cmd] 用法: Effect <效果名> <参数...> [目标id]"

	var effect_name: String = parts[1].to_lower()
	var script_path: String = EFFECT_SCRIPTS.get(effect_name, "")
	if script_path.is_empty():
		return "[Cmd] 未知效果: %s（可用: %s）" % [effect_name, ", ".join(EFFECT_SCRIPTS.keys())]

	var script = load(script_path)
	if script == null:
		return "[Cmd] 无法加载效果脚本: %s" % script_path

	# 根据效果类型解析参数
	var params: Dictionary = {}
	var target: Node = null

	match effect_name:
		"damage":
			if parts.size() < 3:
				return "[Cmd] damage 需要: <伤害值> [目标id]"
			params["amount"] = int(parts[2])
			if parts.size() >= 4:
				target = _find_target(parts[3], context)
			else:
				target = _find_target("Enemy_0", context)
		"draw":
			if parts.size() < 3:
				return "[Cmd] draw 需要: <张数>"
			params["amount"] = int(parts[2])
			target = context.get("player_controller")
		"discard":
			params["amount"] = int(parts[2]) if parts.size() >= 3 else 1
			target = context.get("player_controller")
		"scry":
			params["amount"] = int(parts[2]) if parts.size() >= 3 else 5
			params["draw"] = 0
			target = context.get("player_controller")
		_:
			return "[Cmd] 效果 %s 暂不支持指令参数" % effect_name

	if target == null:
		return "[Cmd] 无目标"

	var effect: BaseEffect = script.new()
	effect.setup(params)

	var player_ctrl: Node = context.get("player_controller")
	var stack = player_ctrl.get("skill_resolver").get("effect_stack")
	var resolve_context: Dictionary = {
		"source": "cmd_effect",
		"player_controller": player_ctrl,
		"deck_manager": player_ctrl.get("deck_manager"),
		"character_stats": player_ctrl.get("character_stats"),
		"targets": [target],
		"source_node": player_ctrl,
		"caster_side": PhaseScript.Side.PLAYER,
	}
	stack.call("push", effect, resolve_context)
	stack.call("resolve_all")
	return "[Cmd] 已施加效果: %s → %s" % [effect_name, str(target.name)]


## Status_on <状态名> <目标id> [层数]
static func _cmd_status_on(parts: PackedStringArray, context: Node) -> String:
	if parts.size() < 3:
		return "[Cmd] 用法: Status_on <状态名> <目标id> [层数]"

	var status_name: String = parts[1]
	var status_data := _load_status_data(status_name)
	if status_data == null:
		return "[Cmd] 找不到状态: %s（检查 Data/Statuses/ 目录）" % status_name

	var target := _find_target(parts[2], context)
	if target == null:
		return "[Cmd] 找不到目标: %s" % parts[2]

	var stacks: int = int(parts[3]) if parts.size() >= 4 else 1

	var sc := _find_component(target, "StatusComponent")
	if sc == null:
		return "[Cmd] 目标无 StatusComponent: %s" % parts[2]

	sc.call("apply_status", status_data, stacks, null, PhaseScript.Side.PLAYER)
	return "[Cmd] 已施加状态: %s x%d → %s" % [status_name, stacks, parts[2]]


## Status_off <状态名> <目标id>
static func _cmd_status_off(parts: PackedStringArray, context: Node) -> String:
	if parts.size() < 3:
		return "[Cmd] 用法: Status_off <状态名> <目标id>"

	var status_name: String = parts[1]
	var target := _find_target(parts[2], context)
	if target == null:
		return "[Cmd] 找不到目标: %s" % parts[2]

	var sc := _find_component(target, "StatusComponent")
	if sc == null:
		return "[Cmd] 目标无 StatusComponent: %s" % parts[2]

	# 查找并移除状态
	var statuses: Array = sc.call("get_statuses")
	for st in statuses:
		if st.data.id == status_name or st.data.status_name == status_name:
			sc.call("remove_status", st)
			return "[Cmd] 已移除状态: %s ← %s" % [status_name, parts[2]]
	return "[Cmd] 目标身上无此状态: %s" % status_name


## Status_trigger <状态名> <目标id>
static func _cmd_status_trigger(parts: PackedStringArray, context: Node) -> String:
	if parts.size() < 3:
		return "[Cmd] 用法: Status_trigger <状态名> <目标id>"

	var status_name: String = parts[1]
	var target := _find_target(parts[2], context)
	if target == null:
		return "[Cmd] 找不到目标: %s" % parts[2]

	var sc := _find_component(target, "StatusComponent")
	if sc == null:
		return "[Cmd] 目标无 StatusComponent: %s" % parts[2]

	# 手动触发 turn_start 事件（触发所有 PERIODIC 状态）
	sc.call("_on_periodic_event", "turn_start")
	return "[Cmd] 已触发 turn_start 周期事件 → %s" % parts[2]


## Victory — 直接战斗胜利
static func _cmd_victory(context: Node) -> String:
	var rule = context.get("defeat_rule")
	if rule == null:
		return "[Cmd] 无 defeat_rule（不在战斗中？）"
	if rule.call("is_battle_over"):
		return "[Cmd] 战斗已结束"
	rule.call("force_win")
	return "[Cmd] 已触发战斗胜利"


# =========================================================
# 辅助函数
# =========================================================

## 根据字符串 id 查找目标节点
static func _find_target(target_id: String, context: Node) -> Node:
	var id: String = target_id.to_lower().strip_edges()

	# 玩家
	if id in ["player", "merlin", "self", "玩家"]:
		return context.get("player_controller")

	# 敌人：Enemy_0 / enemy_0 / 0
	var idx: int = -1
	if id.begins_with("enemy_"):
		var suffix: String = id.substr(6)
		if suffix.is_valid_int():
			idx = suffix.to_int()
	elif id.is_valid_int():
		idx = id.to_int()

	if idx >= 0:
		var controllers: Array = context.call("get_enemy_controllers")
		if idx < controllers.size() and controllers[idx] != null:
			return controllers[idx].get_parent()

	return null


## 在目标节点上查找组件（支持向上查父节点）
static func _find_component(target: Node, comp_name: String) -> Node:
	if target == null:
		return null
	var comp = target.get_node_or_null(comp_name)
	if comp:
		return comp
	var parent = target.get_parent()
	if parent:
		return parent.get_node_or_null(comp_name)
	return null


## 加载状态数据（按文件名或 id/status_name 查找）
# 用 preload 列表代替 DirAccess 扫描，确保 exe 中也能工作
static func _load_status_data(status_name: String) -> Resource:
	# 先按文件名直接加载
	var path := "res://Data/Statuses/%s.tres" % status_name
	var res = load(path)
	if res is StatusData:
		return res

	# 遍历 preload 列表按 id/status_name 匹配
	for sd in STATUS_PRELOAD_LIST:
		if sd is StatusData:
			if sd.id == status_name or sd.status_name == status_name:
				return sd
	return null


## 根据技能 target_type 和上下文解析目标
static func _resolve_skill_targets(skill: Resource, target_context: Dictionary, context: Node) -> Array:
	var target_type: String = skill.call("get_target_type_key")
	match target_type:
		"self":
			return [context.get("player_controller")]
		"player":
			return [context.get("player_controller")]
		"single_enemy":
			if target_context.has("enemy_target"):
				return [target_context["enemy_target"]]
			# 自动选第一个敌人
			var controllers: Array = context.call("get_enemy_controllers")
			if not controllers.is_empty() and controllers[0]:
				return [controllers[0].get_parent()]
			return []
		"all_enemies":
			var result: Array = []
			for ctrl in context.call("get_enemy_controllers"):
				if ctrl:
					result.append(ctrl.get_parent())
			return result
		_:
			return []
