class_name BaseEffect
extends RefCounted

# =========================================================
# 效果基类 (Demo 0.6)
# 职责：定义所有效果的统一执行接口与通用辅助方法
# 约定：
#   - setup(params)  接收静态配置（来自 ConfiguredEffect.params）
#   - execute(context) 接收运行时上下文（targets, caster, deck_manager 等）
#   - 效果不直接修改世界状态，通过 BattleAPI 委托
# =========================================================

# -------------------------
# 运行时变量
# -------------------------
var params: Dictionary = {}
var sound: AudioStream


# =========================================================
# 公开接口
# =========================================================

func setup(p: Dictionary) -> void:
	params = p.duplicate()


func execute(_context: Dictionary) -> void:
	push_warning("[BaseEffect] execute() should be overridden by subclass")


# =========================================================
# 内部实现
# =========================================================

func _append_log(message: String, category: String = "GENERAL") -> void:
	var events_bus: Node = _get_events_bus()
	if events_bus != null and events_bus.has_method("append_battle_log"):
		events_bus.append_battle_log(message, category)


func _get_source_label(context: Dictionary) -> String:
	return str(context.get("source", "effect"))


func _get_player_controller(context: Dictionary):
	return context.get("player_controller")


func _get_deck_manager(context: Dictionary):
	var dm = context.get("deck_manager")
	if dm == null:
		var pc = context.get("player_controller")
		if pc != null:
			dm = pc.get("deck_manager")
	return dm


func _get_events_bus() -> Node:
	var main_loop := Engine.get_main_loop()
	if main_loop == null:
		return null

	var root: Node = main_loop.get("root") as Node
	if root == null:
		return null

	if root.has_node("Events"):
		return root.get_node("Events")

	return null


func _has_property(target, property_name: String) -> bool:
	if not (target is Object):
		return false

	for property_info in target.get_property_list():
		if str(property_info.get("name", "")) == property_name:
			return true

	return false


# =========================================================
# 参数 / 对象解析（Demo 1.7）
# =========================================================

## 取整数参数；支持 "<key>_expr" 用表达式动态求值
##   例：params.amount = 5；或 params.amount_expr = "info.hand_size"
func _param_int(context: Dictionary, key: String, default_value: int = 0) -> int:
	var expr_key := key + "_expr"
	if params.has(expr_key):
		var txt := str(params[expr_key]).strip_edges()
		if not txt.is_empty():
			var r := ConditionEvaluator.evaluate_value(txt, context)
			if bool(r.get("ok", false)):
				return int(r.get("value", default_value))
			_append_log("参数表达式失败 %s: %s" % [txt, str(r.get("error", ""))], "SYSTEM")
	return int(params.get(key, default_value))


## 效果对象：params.target = "skill"(默认) / "self" / "all_enemies"
## 兼容旧参数 self_target=true
func _resolve_targets(context: Dictionary) -> Array:
	var mode := str(params.get("target", "skill"))
	if bool(params.get("self_target", false)):
		mode = "self"

	match mode:
		"self":
			var s = context.get("source_node")
			return [s] if s != null else []
		"all_enemies":
			var out: Array = []
			for e in BattleQuery.enemy_nodes(context):
				if not BattleQuery.is_dead(e):
					out.append(e)
			return out
		"enemies_by_id":
			return BattleQuery.enemies_by_id(context, str(params.get("enemy_id", "")))
		_:
			return context.get("targets", [])


## hand_manager 全场唯一（玩家身上），context 没有时从 player_controller 兜底
func _get_hand_manager(context: Dictionary):
	var hm = context.get("hand_manager")
	if hm == null:
		var pc = context.get("player_controller")
		if pc != null:
			hm = pc.get("hand_manager")
	return hm


## 带 battle_start_only:true 的效果，只在战斗开始阶段执行
## （hold 在牌被销毁时会重算，一次性效果靠这个标记避免重复触发）
func _skip_if_not_battle_start(context: Dictionary) -> bool:
	if not bool(params.get("battle_start_only", false)):
		return false
	return not bool(context.get("is_battle_start", false))
