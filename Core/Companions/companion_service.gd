class_name CompanionService
extends RefCounted

# =========================================================
# 随从服务 (Demo 1.8-P5)
# 职责：
#   - 读随从注册表
#   - 获取/激活随从（默认上限 1，由 CharacterStats.max_companions 控制）
#   - 玩家回合结束时执行当前随从的固定效果序列
# 说明：
#   - 数据层不直接操作场景树；目标解析由 CompanionController 完成
#   - 效果复用 EffectStack，行为等价于一张持有型卡牌的回合末触发
# =========================================================

const REGISTRY_PATH := "res://Generated/companion_registry.gd"
const EFFECT_STACK_SCRIPT := preload("res://Core/Resolver/effect_stack.gd")


# =========================================================
# 数据
# =========================================================

static func _registry():
	return load(REGISTRY_PATH) if ResourceLoader.exists(REGISTRY_PATH) else null


static func all_entries() -> Dictionary:
	var reg = _registry()
	return reg.all_entries() if reg != null else {}


static func get_data(id: String):
	if id.is_empty():
		return null
	var reg = _registry()
	if reg == null:
		return null
	return reg.get_entry(id)


# =========================================================
# 获取 / 激活
# =========================================================

static func get_owned_ids(stats) -> Array:
	if stats == null:
		return []
	var raw = stats.get("companions")
	return raw.duplicate() if raw is Array else []


static func get_max_count(stats) -> int:
	if stats == null:
		return 1
	if stats.has_method("get_max_companions"):
		return maxi(int(stats.call("get_max_companions")), 1)
	var raw = stats.get("max_companions")
	return maxi(int(raw), 1) if raw != null else 1


static func get_active_id(stats) -> String:
	if stats == null:
		return ""
	if stats.has_method("get_active_companion_id"):
		return str(stats.call("get_active_companion_id"))
	return str(stats.get("active_companion_id"))


static func get_active(stats):
	return get_data(get_active_id(stats))


## 获得随从。默认上限 1，已拥有/超上限时失败。
## 返回 {ok: bool, message: String, id: String}
static func grant(stats, id: String) -> Dictionary:
	if stats == null:
		return {"ok": false, "message": "没有角色状态，无法获得随从", "id": id}
	var data = get_data(id)
	if data == null:
		return {"ok": false, "message": "找不到随从: %s" % id, "id": id}

	if stats.has_method("has_companion") and stats.has_companion(id):
		return {"ok": false, "message": "已拥有随从: %s" % data.companion_name, "id": id}

	var owned := get_owned_ids(stats)
	if owned.size() >= get_max_count(stats):
		return {"ok": false, "message": "随从数量已达上限（%d）" % get_max_count(stats), "id": id}

	var added := false
	if stats.has_method("add_companion"):
		added = bool(stats.call("add_companion", id))
	else:
		owned.append(id)
		stats.set("companions", owned)
		added = true
	if not added:
		return {"ok": false, "message": "获得随从失败: %s" % data.companion_name, "id": id}

	Events.companion_changed.emit(id)
	return {"ok": true, "message": "获得随从: %s" % data.companion_name, "id": id}


## 切换当前出战随从（默认上限 1 时通常无需调用）
static func set_active(stats, id: String) -> bool:
	if stats == null or not stats.has_method("set_active_companion"):
		return false
	if not stats.set_active_companion(id):
		return false
	Events.companion_changed.emit(id)
	return true


# =========================================================
# 回合末执行
# =========================================================

## 执行当前随从的固定效果。context 需包含 targets / player_controller /
## deck_manager / hand_manager / character_stats / battle_controller。
## 返回执行的效果数量（没有随从/没有效果时为 0）。
static func execute_turn_end(stats, context: Dictionary) -> int:
	var data = get_active(stats)
	if data == null or not data.has_effects():
		return 0

	var effects: Array = data.create_effects()
	if effects.is_empty():
		return 0

	var stack = context.get("effect_stack")
	if stack == null:
		stack = EFFECT_STACK_SCRIPT.new()
		context = context.duplicate()
		context["effect_stack"] = stack

	for i in range(effects.size() - 1, -1, -1):
		stack.push(effects[i], context)
	await stack.resolve_all()
	return effects.size()
