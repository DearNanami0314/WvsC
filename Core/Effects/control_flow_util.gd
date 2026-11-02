class_name ControlFlowUtil
extends RefCounted

# =========================================================
# 控制流效果工具 (Demo 1.6)
# 职责：
#   - 取当前技能链的 EffectStack
#   - 把 Array[ConfiguredEffect] 实例化为已 setup 的 BaseEffect 列表
#   - 逆序压栈（LIFO：后压先弹，保证配置顺序 = 执行顺序）
#   - 提供静态嵌套深度上限常量
# 说明：控制流效果只压栈，不直接调用子效果 execute，不修改世界状态
# =========================================================


# -------------------------
# 常量
# -------------------------
## 控制流静态嵌套上限（防御配置自引用 / 超深嵌套）
const MAX_CONTROL_FLOW_DEPTH := 16

## 效果脚本缓存（path -> GDScript）：避免运行时反复 load，
## 同时降低 headless 退出期 GDScript 资源 teardown 的偶发崩溃率
static var _script_cache: Dictionary = {}


# =========================================================
# 公开接口
# =========================================================

## 取当前技能链的 EffectStack
## 优先 context["effect_stack"]；玩家技能链未注入该键时回退到 player_controller
static func get_stack(context: Dictionary) -> EffectStack:
	var s := context.get("effect_stack") as EffectStack
	if s != null:
		return s
	# 回退（防御）：正常各路径均已在 context 注入 effect_stack；
	# 万一缺失，尝试从 player_controller 取
	var pc = context.get("player_controller")
	if pc != null and pc.has_method("get_effect_stack"):
		return pc.get_effect_stack()
	return null


## 加载效果脚本（带缓存）
static func _load_script(path: String):
	if _script_cache.has(path):
		return _script_cache[path]
	var script = load(path)
	if script != null:
		_script_cache[path] = script
	return script


## 将 ConfiguredEffect 列表实例化为已 setup 参数的 BaseEffect 列表
static func build_effects(configs) -> Array[BaseEffect]:
	var out: Array[BaseEffect] = []
	if configs == null:
		return out
	for config in configs:
		if not (config is ConfiguredEffect):
			continue
		var path: String = (config as ConfiguredEffect).effect_script_path
		if path.is_empty():
			continue
		var effect_script = _load_script(path)
		if effect_script == null:
			push_warning("[ControlFlowUtil] 无法加载效果脚本: %s" % path)
			continue
		var effect: BaseEffect = effect_script.new()
		effect.setup((config as ConfiguredEffect).params)
		out.append(effect)
	return out


## 逆序压入（LIFO：后压先弹 → 配置顺序即执行顺序）
static func push_reversed(stack: EffectStack, effects: Array, context: Dictionary) -> void:
	if stack == null:
		return
	for i in range(effects.size() - 1, -1, -1):
		stack.push(effects[i], context)
