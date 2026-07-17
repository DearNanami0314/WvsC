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
	return context.get("deck_manager")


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
