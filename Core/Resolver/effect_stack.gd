class_name EffectStack
extends RefCounted

# =========================================================
# 效果栈 (Demo 0.6, LIFO / Demo 1.1 D6 升级为协程)
# 职责：维护效果实例的栈，resolve_all() 循环弹出栈顶执行
#       支持执行中动态压入新效果（条件/反应效果）
# 约定：
#   - 调用方负责顺序压入（保证先执行）
#   - 效果执行中可压入新效果，新效果会插队先于剩余效果执行
#   - D6 (Demo 1.1): resolve_all 升级为协程, await effect.execute
#     以支持带异步交互的效果 (choose_one_of_three 等)
#     所有调用方必须 await 此方法
#
# 双通道：普通栈 + 优先栈
#   - push_priority 压入优先栈，resolve_all 每次取下一个普通效果前
#     会先清空优先栈（高优先级效果插队）
#   - 普通栈正在结算时若需要“立刻”执行优先效果（例如受伤选择期间
#     压入的弃牌/销毁），可 await resolve_priority()，它独立于普通栈
#     的 _resolving 守卫，可在外层效果执行中途立即结算
# =========================================================

# -------------------------
# 配置
# -------------------------
const MAX_RESOLVE_DEPTH := 1000

# -------------------------
# 运行时数据
# -------------------------
var _stack: Array = []
var _priority_stack: Array = []
## 普通栈是否正在 resolve_all 中（重入守卫）
var _resolving: bool = false
## 优先栈是否正在 resolve_priority 中（重入守卫）
var _resolving_priority: bool = false


# =========================================================
# 公开接口
# =========================================================

## 将效果压入普通栈
## 调用时机：SkillResolver 将给定效果按逆序压入、条件效果动态压入等
func push(effect: BaseEffect, context: Dictionary) -> void:
	_push_into(_stack, effect, context)


## 将效果压入优先栈（下次取普通效果前先执行；也可用 resolve_priority 立即执行）
func push_priority(effect: BaseEffect, context: Dictionary) -> void:
	_push_into(_priority_stack, effect, context)


func _push_into(target: Array, effect: BaseEffect, context: Dictionary) -> void:
	if effect == null:
		return
	# 多个效果共享同一个上下文：压入时效果拿到的 vars 是同一份浅拷贝引用，
	# 供 set_var / amount_expr / 控制流表达式使用
	if not context.has("vars"):
		context["vars"] = {}
	target.push_back({"effect": effect, "context": context.duplicate()})


## 循环执行两个栈，直到栈为空或达到上限
## 普通栈每执行一个效果前，先清空优先栈（插队）。
## 如果普通栈已经在结算，本次调用直接返回；内部新压入的效果交由当前循环处理
## 调用方必须 await 此方法
func resolve_all() -> void:
	if _resolving:
		return
	_resolving = true
	await _resolve_all_loop()
	_resolving = false


## 立即结算优先栈（可在普通栈 resolve_all 执行中途调用）
## 优先栈已有结算循环时重入直接返回，新压入的效果由当前循环处理
func resolve_priority() -> void:
	if _resolving_priority:
		return
	_resolving_priority = true
	Log.d("[DBG-EffectStack] resolve_priority: 开始, priority_size=%d" % _priority_stack.size())
	await _resolve_loop(_priority_stack)
	_resolving_priority = false


## 实际驱动循环（仅供 resolve_all 调用，保证 _resolving 一定复位）
func _resolve_all_loop() -> void:
	var iterations := 0
	Log.d("[DBG-EffectStack] resolve_all: 开始, stack_size=%d" % _stack.size())

	while not _stack.is_empty() or not _priority_stack.is_empty():
		if not _priority_stack.is_empty():
			await resolve_priority()
			if _stack.is_empty():
				continue
		iterations += 1
		if iterations > MAX_RESOLVE_DEPTH:
			push_warning("[EffectStack] 达到最大结算深度 %d，强制中断" % MAX_RESOLVE_DEPTH)
			_stacks_clear()
			return
		var entry = _stack.pop_back()
		if entry.effect:
			await entry.effect.execute(entry.context)


func _resolve_loop(target: Array) -> void:
	var iterations := 0
	while not target.is_empty():
		iterations += 1
		if iterations > MAX_RESOLVE_DEPTH:
			push_warning("[EffectStack] 优先栈达到最大结算深度 %d，强制中断" % MAX_RESOLVE_DEPTH)
			target.clear()
			return
		var entry = target.pop_back()
		if entry.effect:
			await entry.effect.execute(entry.context)


## 栈是否为空（普通栈与优先栈都为空）
func is_empty() -> bool:
	return _stack.is_empty() and _priority_stack.is_empty()


## 清空双栈
func clear() -> void:
	_stacks_clear()


func _stacks_clear() -> void:
	_stack.clear()
	_priority_stack.clear()


## 当前栈深度（普通栈 + 优先栈）
func depth() -> int:
	return _stack.size() + _priority_stack.size()


## 优先栈深度
func priority_depth() -> int:
	return _priority_stack.size()


## 是否正在普通结算（重入判断）
func is_resolving() -> bool:
	return _resolving
