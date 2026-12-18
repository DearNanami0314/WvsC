class_name TimeAxis
extends RefCounted

# =========================================================
# 共享时间轴 (Demo 1.8-P3)
# 职责：
#   - 只有「混沌因子」怪物注册 token
#   - 所有 token 共享同一条轴（固定长度 12）
#   - 时间推进 / 敌方非单张技能实际伤害 → 所有 token 一起前进
#   - token 到 0 → 该怪物排队时间轴技能，token 回到起点
#   - 触发技能由外部在“效果栈为空”时 flush
# 说明：通过 duck typing 操作 EnemyController，避免脚本循环依赖
# =========================================================

const LENGTH := 12

## [{controller, start, position, skill_id}]
var _tokens: Array = []
## 已排队等待执行的控制器（去重、保持顺序）
var _pending: Array = []
## 剩余暂停轮数（>0 时跳过所有推进）
var paused_rounds: int = 0


# =========================================================
# 注册
# =========================================================

func register(controller, start: int, skill_id: String) -> bool:
	if controller == null or skill_id.strip_edges().is_empty():
		return false
	start = clampi(start, 1, LENGTH)

	for t in _tokens:
		if t.controller == controller:
			t.start = start
			t.position = start
			t.skill_id = skill_id
			controller.setup_time_axis(start, skill_id)
			return true

	_tokens.append({
		"controller": controller,
		"start": start,
		"position": start,
		"skill_id": skill_id,
	})
	controller.setup_time_axis(start, skill_id)
	return true


func unregister(controller) -> void:
	for i in range(_tokens.size() - 1, -1, -1):
		if _tokens[i].controller == controller:
			_tokens.remove_at(i)
	_pending.erase(controller)


func is_active() -> bool:
	return not _tokens.is_empty()


func active_count() -> int:
	return _tokens.size()


func get_positions() -> Dictionary:
	var out := {}
	for t in _tokens:
		if t.controller != null:
			out[str(t.controller.get("_enemy_index"))] = int(t.position)
	return out


# =========================================================
# 推进
# =========================================================

## 所有 token 前进 amount（伤害推进 / 玩家 effect advance）
func advance(amount: int, _reason: String = "") -> Array:
	if amount <= 0 or paused_rounds > 0 or _tokens.is_empty():
		return []
	return _advance_uniform(amount)


## 一轮结束：所有 token 基础 -1；二阶段 token 额外推进
func advance_round_end() -> Array:
	if paused_rounds > 0:
		paused_rounds -= 1
		return []
	if _tokens.is_empty():
		return []

	var hits: Array = []
	for t in _tokens:
		if _is_dead(t.controller):
			continue
		var extra := 0
		if t.controller.has_method("get_time_bar_extra_tick"):
			extra = int(t.controller.get_time_bar_extra_tick())
		var step := maxi(1 + extra, 1)
		var old := int(t.position)
		t.position = maxi(old - step, 0)
		t.controller.set_axis_position(t.position)
		if t.position <= 0:
			hits.append({"token": t, "old": old})

	return _apply_hits(hits)


## 玩家效果：所有 token 延迟（向起点方向回退）
func delay_all(amount: int) -> void:
	if amount <= 0 or paused_rounds > 0:
		return
	for t in _tokens:
		if _is_dead(t.controller):
			continue
		t.position = mini(int(t.position) + amount, int(t.start))
		t.controller.set_axis_position(t.position)


## 玩家效果：所有 token 回到起点
func reset_all() -> void:
	for t in _tokens:
		if _is_dead(t.controller):
			continue
		t.position = int(t.start)
		t.controller.set_axis_position(t.position)


## 玩家效果：暂停 N 轮（同时跳过轮末 tick 与伤害推进）
func pause(rounds: int) -> void:
	paused_rounds = maxi(paused_rounds, rounds)


# =========================================================
# 待触发
# =========================================================

## 取出并清空待执行控制器
func take_pending() -> Array:
	var out := _pending.duplicate()
	_pending.clear()
	return out


# =========================================================
# 内部
# =========================================================

func _advance_uniform(amount: int) -> Array:
	var hits: Array = []
	for t in _tokens:
		if _is_dead(t.controller):
			continue
		var old := int(t.position)
		t.position = maxi(old - amount, 0)
		t.controller.set_axis_position(t.position)
		if t.position <= 0:
			hits.append({"token": t, "old": old})
	return _apply_hits(hits)


func _apply_hits(hits: Array) -> Array:
	if hits.is_empty():
		return []
	# 位置更低（更接近 0）的先触发
	hits.sort_custom(func(a, b): return int(a.old) < int(b.old))

	var triggered: Array = []
	for h in hits:
		var t: Dictionary = h.token
		var ctrl = t.controller
		t.position = int(t.start)
		ctrl.set_axis_position(t.position)
		ctrl.queue_time_axis_skill(str(t.skill_id))
		if not _pending.has(ctrl):
			_pending.append(ctrl)
		triggered.append(ctrl)
	return triggered


func _is_dead(controller) -> bool:
	if controller == null:
		return true
	if controller.has_method("is_time_axis_dead"):
		return bool(controller.is_time_axis_dead())
	return false
