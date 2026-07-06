class_name EffectStack
extends RefCounted

# =========================================================
# 效果栈 (Demo 0.6, LIFO)
# 职责：维护效果实例的栈，resolve_all() 循环弹出栈顶执行
#       支持执行中动态压入新效果实现连锁/响应机制
# 约定：
#   - 技能效果按逆序压入（保证正序执行）
#   - 结算中新压入的效果会先于剩余效果执行（后进先出）
# =========================================================

# -------------------------
# 常量
# -------------------------
const MAX_RESOLVE_DEPTH := 1000

# -------------------------
# 运行时变量
# -------------------------
var _stack: Array = []


# =========================================================
# 公开接口
# =========================================================

## 将效果压入栈顶
## 调用时机：SkillResolver 将技能效果逆序压入、或连锁效果动态压入
func push(effect: BaseEffect, context: Dictionary) -> void:
	if effect == null:
		return
	_stack.push_back({"effect": effect, "context": context.duplicate()})


## 循环弹出栈顶执行，直到栈空或达到最大结算深度
func resolve_all() -> void:
	var iterations := 0
	Log.d("[DBG-EffectStack] resolve_all: 开始, stack_size=%d" % _stack.size())

	while not _stack.is_empty():
		iterations += 1
		if iterations > MAX_RESOLVE_DEPTH:
			push_warning("[EffectStack] 达到最大结算深度 %d，强制中断" % MAX_RESOLVE_DEPTH)
			_stack.clear()
			return

		var entry = _stack.pop_back()
		if entry.effect:
			entry.effect.execute(entry.context)


## 栈是否为空
func is_empty() -> bool:
	return _stack.is_empty()


## 清空栈
func clear() -> void:
	_stack.clear()


## 当前栈深度（调试用）
func depth() -> int:
	return _stack.size()
