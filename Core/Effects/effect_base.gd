class_name EffectBase
extends RefCounted

# =========================================================
# 效果基类（Demo 0.3 Phase 2）
# 职责：定义所有效果的统一执行接口与通用辅助方法
# 约定：targets 为目标数组，context 为上下文字典
# =========================================================


# -------------------------
# 运行时变量
# -------------------------
var amount: int = 0
var sound: AudioStream


# =========================================================
# 公开接口
# =========================================================

func execute(_targets: Array, _context: Dictionary = {}) -> void:
	push_warning("[EffectBase] execute() should be overridden by subclass")


# =========================================================
# 内部实现
# =========================================================

func _append_log(message: String) -> void:
	var events_bus = _get_events_bus()
	if events_bus and events_bus.has_method("append_battle_log"):
		events_bus.append_battle_log(message)


func _get_source_label(context: Dictionary) -> String:
	var source = context.get("source", "effect")
	return str(source)


func _get_player_controller(context: Dictionary):
	return context.get("player_controller")


func _get_deck_manager(context: Dictionary):
	return context.get("deck_manager")


func _get_events_bus():
	var main_loop = Engine.get_main_loop()
	if main_loop == null:
		return null

	var root = main_loop.get("root")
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
