class_name EffectStack
extends RefCounted

# =========================================================
# 效果栈 (Demo 0.6, LIFO / Demo 1.1 D6 升级为协程)
# 职责：维护效果实例的栈，resolve_all() 循环弹出栈顶执行
#       支持执行中动态压入新效果实现连锁/响应机制
# 约定：
#   - 技能效果按逆序压入（保证正序执行）
#   - 结算中新压入的效果会先于剩余效果执行（后进先出）
#   - D6 (Demo 1.1): resolve_all 升级为协程, await effect.execute
#     适配塔罗操控效果 (choose_one_of_three 等异步分支)
#     所有调用方必须 await 此函数
# =========================================================

# -------------------------
# 常量
# -------------------------
const MAX_RESOLVE_DEPTH := 1000

# -------------------------
# 运行时变量
# -------------------------
var _stack: Array = []
## 重入守卫：true = 已有一个最外层 resolve_all 正在驱动 pop。
## 结算过程中再触发的效果只负责 push，pop 一律交给这个最外层循环处理。
var _resolving: bool = false


# =========================================================
# 公开接口
# =========================================================

## 将效果压入栈顶
## 调用时机：SkillResolver 将技能效果逆序压入、或连锁效果动态压入
func push(effect: BaseEffect, context: Dictionary) -> void:
	if effect == null:
		return
	# 共享变量袋：同一技能链压入的效果共享同一个 vars（浅拷贝保留引用），
	# 供 set_var / amount_expr / 条件表达式使用
	if not context.has("vars"):
		context["vars"] = {}
	_stack.push_back({"effect": effect, "context": context.duplicate()})


## 循环弹出栈顶执行，直到栈空或达到最大结算深度。
## ★ 重入守卫：若已有最外层在结算，本次调用直接返回——内层触发只 push，
##   pop 全部交给最外层统一处理（LIFO），从而避免同一栈上多个循环交错。
## 副作用: 调用方必须 await 此函数
func resolve_all() -> void:
	if _resolving:
		return
	_resolving = true
	await _resolve_loop()
	_resolving = false


## 实际驱动循环（仅供 resolve_all 调用，保证 _resolving 一定复位）
func _resolve_loop() -> void:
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
			await entry.effect.execute(entry.context)


## 栈是否为空
func is_empty() -> bool:
	return _stack.is_empty()


## 清空栈
func clear() -> void:
	_stack.clear()


## 当前栈深度（调试用）
func depth() -> int:
	return _stack.size()


## 是否正在驱动结算（调试/断言用）
func is_resolving() -> bool:
	return _resolving
