class_name EnvironmentState
extends RefCounted

# =========================================================
# 天气 / 场地持久状态 (Demo 1.7.3)
# 职责：
#   - 保存当前天气/场地与剩余时间
#   - 设置 / 替换 / 刷新 / 延长
#   - 计时：完整战斗轮、塔罗翻牌
#   - 自然结束 → 回到常态（宁静 / 虚空）
# =========================================================

const KIND_WEATHER := EnvironmentData.Kind.WEATHER
const KIND_FIELD := EnvironmentData.Kind.FIELD

var weather: Dictionary = {}
var field: Dictionary = {}


func _init() -> void:
	reset_to_defaults()


func reset_to_defaults() -> void:
	weather = _default_slot(KIND_WEATHER)
	field = _default_slot(KIND_FIELD)


func _default_slot(kind: int) -> Dictionary:
	var d := EnvironmentLibrary.get_default(kind)
	return {
		"id": d.id if d != null else "",
		"remaining": -1,
		"source": "default",
	}


# =========================================================
# 读取
# =========================================================

func slot(kind: int) -> Dictionary:
	return weather if kind == KIND_WEATHER else field


func active_id(kind: int) -> String:
	return str(slot(kind).get("id", ""))


func remaining(kind: int) -> int:
	return int(slot(kind).get("remaining", -1))


func active_data(kind: int) -> EnvironmentData:
	return EnvironmentLibrary.get_entry(active_id(kind))


func default_id(kind: int) -> String:
	return EnvironmentLibrary.default_id(kind)


func is_default_active(kind: int) -> bool:
	var d := active_data(kind)
	return d != null and d.is_default


# =========================================================
# 设置
# =========================================================

## duration = -2 表示使用 EnvironmentData.default_duration；
## mode: replace / refresh / extend
func set_environment(kind: int, id: String, duration: int = -2,
		mode: String = "replace", source: String = "") -> bool:
	var data := EnvironmentLibrary.get_entry(id)
	if data == null:
		push_warning("[EnvironmentState] 未知环境 id: %s" % id)
		return false

	var s := slot(kind)
	var old_id := str(s.get("id", ""))

	var target_duration := duration
	if target_duration == -2:
		target_duration = data.default_duration

	# 常态：清除覆盖
	if data.is_default:
		s["id"] = id
		s["remaining"] = -1
		s["source"] = "default"
		_emit_changed()
		_emit_event("reverted" if old_id != id else "refreshed", kind, id)
		return true

	# 同 ID：刷新 / 延长
	if old_id == id:
		if target_duration < 0:
			s["remaining"] = -1
		elif mode == "extend":
			s["remaining"] = maxi(0, int(s.get("remaining", 0))) + maxi(1, target_duration)
		else:
			s["remaining"] = maxi(1, target_duration)
		s["source"] = source
		_emit_changed()
		_emit_event("refreshed", kind, id)
		return true

	# 不同 ID：替换（不触发 expired / 不回默认）
	s["id"] = id
	s["remaining"] = -1 if target_duration < 0 else maxi(1, target_duration)
	s["source"] = source
	_emit_changed()
	_emit_event("applied", kind, id)
	return true


# =========================================================
# 计时
# =========================================================

## 单个环境 -1；自然结束后回到常态
func tick_kind(kind: int, _reason: String = "") -> bool:
	var s := slot(kind)
	var id := str(s.get("id", ""))
	if id.is_empty():
		return false
	# 常态不参与计时
	if id == default_id(kind):
		return false
	var rem := int(s.get("remaining", -1))
	if rem < 0:
		return false

	rem -= 1
	if rem <= 0:
		_emit_event("expired", kind, id)
		s["id"] = default_id(kind)
		s["remaining"] = -1
		s["source"] = "default"
		_emit_changed()
		_emit_event("reverted", kind, str(s.get("id", "")))
	else:
		s["remaining"] = rem
		_emit_changed()
	return true


func tick_all(reason: String = "") -> void:
	tick_kind(KIND_WEATHER, reason)
	tick_kind(KIND_FIELD, reason)


# =========================================================
# 数值修正
# =========================================================

## 当前天气+场地的伤害倍率（按伤害类型）
func get_damage_multiplier(damage_type: String) -> float:
	var mult := 1.0
	for kind in [KIND_WEATHER, KIND_FIELD]:
		var d := active_data(kind)
		if d == null:
			continue
		var map = d.modifiers.get("damage_multiplier_by_type", {})
		if map is Dictionary and map.has(damage_type):
			mult *= float(map[damage_type])
	return mult


## 当前天气+场地的加法修正（heal_bonus / block_bonus / draw_bonus / status_stacks_bonus）
func get_bonus(key: String) -> int:
	var total := 0
	for kind in [KIND_WEATHER, KIND_FIELD]:
		var d := active_data(kind)
		if d == null:
			continue
		total += int(d.modifiers.get(key, 0))
	return total


# =========================================================
# 存档
# =========================================================

func to_dict() -> Dictionary:
	return {
		"weather": weather.duplicate(),
		"field": field.duplicate(),
	}


static func from_dict(data: Dictionary) -> EnvironmentState:
	var s := EnvironmentState.new()
	if data.is_empty():
		return s

	var w: Dictionary = data.get("weather", {})
	var f: Dictionary = data.get("field", {})
	s.weather = _sanitize_slot(w, KIND_WEATHER)
	s.field = _sanitize_slot(f, KIND_FIELD)
	return s


static func _sanitize_slot(raw: Dictionary, kind: int) -> Dictionary:
	var id := str(raw.get("id", ""))
	if id.is_empty() or EnvironmentLibrary.get_entry(id) == null:
		return {
			"id": EnvironmentLibrary.default_id(kind),
			"remaining": -1,
			"source": "default",
		}
	var d := EnvironmentLibrary.get_entry(id)
	return {
		"id": id,
		"remaining": -1 if (d != null and d.is_default) else int(raw.get("remaining", 1)),
		"source": str(raw.get("source", "")),
	}


# =========================================================
# 广播
# =========================================================

func _emit_changed() -> void:
	Events.environment_changed.emit(
		active_id(KIND_WEATHER), remaining(KIND_WEATHER),
		active_id(KIND_FIELD), remaining(KIND_FIELD),
	)


func _emit_event(event_name: String, kind: int, id: String) -> void:
	Events.environment_event.emit(event_name, kind, id)
