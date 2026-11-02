class_name TarotDrawStateMachine
extends Node

# =========================================================
# 塔罗抽牌状态机 (Demo 1.4)
# 职责：管理抽牌视图的状态切换，风格对齐 SkillTokenStateMachine
# 详见：开发文档/塔罗抽牌视图-设计方案.md §6
# =========================================================

# -------------------------
# 状态名常量
# -------------------------
const STATE_IDLE := &"IdleState"
const STATE_DRAWING := &"DrawingState"
const STATE_SELECTING := &"SelectingState"
const STATE_EFFECT_SELECTING := &"EffectSelectingState"
const STATE_RESOLVING := &"ResolvingState"

# -------------------------
# 运行时
# -------------------------
var current_state: TarotDrawState = null
var states: Dictionary = {}
var controller = null


## 注入控制器
func setup(ctrl) -> void:
	controller = ctrl


## 注册状态（须在 setup 之后调用）
func register_state(state_name: StringName, state: TarotDrawState) -> void:
	if state == null:
		return
	state.name = String(state_name)
	states[state_name] = state
	state.controller = controller
	state.transition_requested.connect(_on_transition_requested)
	add_child(state)


## 启动到初始状态
func start(initial_name: StringName) -> void:
	transition_to(initial_name, {})


## 切换状态
func transition_to(state_name: StringName, msg: Dictionary = {}) -> void:
	if not states.has(state_name):
		push_warning("[TarotDrawStateMachine] 未注册状态: %s" % state_name)
		return
	if current_state != null:
		current_state.exit()
	current_state = states[state_name]
	current_state.enter(msg)


func _on_transition_requested(state_name: StringName, msg: Dictionary) -> void:
	transition_to(state_name, msg)
