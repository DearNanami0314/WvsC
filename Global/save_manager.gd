extends Node

# =========================================================
# 存档管理器 (Autoload: SaveManager)
# 职责：存/读/删存档，单槽位设计
#   存档时机：每进入一个探索/战斗节点时自动存档
#   读档时机：游戏启动时有存档则自动恢复
#
# 存档结构 (v3 Demo 1.10):
#   {
#     "save_version": 3,
#     "timestamp": "2026-07-10T12:30:00",
#     "run_config_id": "gate_of_boundary",
#     "run_state": { run_phase, current_node_id, visited_node_ids, run_seed, tarot_state },
#     "character_stats": { id, hp, draw_pile, ... }
#   }
#
# 版本策略：v2 及以下旧档迁移到 v3（缺字段由各 load_from_save 默认值补齐）；
#   不支持版本 / 损坏存档保留原文件并返回空，不静默删档。
# =========================================================

const SAVE_PATH := "user://save.json"
const SAVE_TMP_PATH := "user://save.json.tmp"
const SAVE_VERSION := 3


## 存档（从 RunManager 当前状态生成）
func save_game() -> bool:
	Log.d("[SaveManager] save_game 入口: run_state=%s, character_stats=%s" % [
		str(RunManager.run_state), str(RunManager.character_stats)
	])
	if RunManager.run_state == null or RunManager.character_stats == null:
		Log.d("[SaveManager] 无法存档：run_state 或 character_stats 为空")
		return false

	Log.d("[SaveManager] 构建存档数据...")
	var save_data := {
		"save_version": SAVE_VERSION,
		"timestamp": Time.get_datetime_string_from_system(false, true),
		"run_config_id": RunManager.run_state.run_config.run_id if RunManager.run_state.run_config else "",
		"run_state": RunManager.run_state.export_save(),
		"character_stats": _export_character_save(),
	}
	Log.d("[SaveManager] run_state: phase=%d current_node_id=%s, draw_pile=%d, discard_pile=%d" % [
		RunManager.run_state.run_phase,
		RunManager.run_state.current_node_id,
		RunManager.character_stats.draw_pile.size(),
		RunManager.character_stats.discard_pile.size(),
	])

	Log.d("[SaveManager] JSON.stringify 开始...")
	var json_string := JSON.stringify(save_data, "  ")
	Log.d("[SaveManager] JSON.stringify 完成, 长度=%d 字符" % json_string.length())

	# 先写临时文件再替换，避免写到一半崩溃损坏旧存档
	var file := FileAccess.open(SAVE_TMP_PATH, FileAccess.WRITE)
	if file == null:
		Log.d("[SaveManager] 存档失败：无法写入临时文件 (%s)" % SAVE_TMP_PATH)
		return false

	file.store_string(json_string)
	file.close()
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
	var rename_err := DirAccess.rename_absolute(SAVE_TMP_PATH, SAVE_PATH)
	if rename_err != OK:
		Log.d("[SaveManager] 存档失败：无法替换存档文件 (err=%d)" % rename_err)
		return false
	Log.d("[SaveManager] 存档成功: 节点=%s, 时间=%s" % [
		RunManager.run_state.current_node_id, save_data.timestamp
	])
	Log.s("存档已保存: phase=%d node=%s" % [RunManager.run_state.run_phase, RunManager.run_state.current_node_id], "SYSTEM")
	return true


## 读档（返回完整存档字典，或空字典）
## D8: 旧版不兼容 → 自动删档 + 返回空
func load_game() -> Dictionary:
	if not has_save():
		return {}

	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		Log.d("[SaveManager] 读档失败：无法读取文件")
		return {}

	var json_string := file.get_as_text()
	file.close()

	var json := JSON.new()
	if json.parse(json_string) != OK:
		var err_msg: String = str(json.get_error_message()) if json.has_method("get_error_message") else "unknown"
		var err_line: int = int(json.get_error_line()) if json.has_method("get_error_line") else -1
		Log.d("[SaveManager] 读档失败：JSON 解析错误: %s (行 %d)" % [err_msg, err_line])
		Log.s("存档损坏 (JSON 解析失败), 保留原文件不加载", "SYSTEM")
		return {}

	var data = json.data
	if data == null or not (data is Dictionary):
		Log.d("[SaveManager] 读档失败：数据不是 Dictionary")
		return {}

	# 版本检查 (优先 save_version, 兼容旧版 "version" 字段)
	var ver: int = int(data.get("save_version", data.get("version", 0)))
	if ver < 2 or ver > SAVE_VERSION:
		Log.s("存档版本不兼容 (expected<=%d, got=%d), 保留原文件不加载" % [SAVE_VERSION, ver], "SYSTEM")
		return {}
	if ver < SAVE_VERSION:
		data = _migrate_save(data, ver)
		if data.is_empty():
			return {}

	if not (data.get("run_state", null) is Dictionary) or not (data.get("character_stats", null) is Dictionary):
		Log.d("[SaveManager] 读档失败：缺少 run_state 或 character_stats")
		return {}

	Log.d("[SaveManager] 读档成功: phase=%d 节点=%s" % [
		int(data.get("run_state", {}).get("run_phase", -1)),
		data.get("run_state", {}).get("current_node_id", "?")
	])
	return data


## 旧版存档迁移：v2 -> v3。缺字段由 RunState/CharacterStats.load_from_save 默认值补齐。
func _migrate_save(data: Dictionary, from_version: int) -> Dictionary:
	if from_version == 2:
		var migrated := data.duplicate(true)
		migrated["save_version"] = SAVE_VERSION
		Log.s("存档已从 v2 迁移到 v%d" % SAVE_VERSION, "SYSTEM")
		return migrated
	Log.s("存档版本过旧 (got=%d)，保留原文件不加载" % from_version, "SYSTEM")
	return {}


## 是否有存档
func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


## 删除存档
func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(SAVE_PATH)
		Log.d("[SaveManager] 存档已删除")
		Log.s("存档已删除", "SYSTEM")


# =========================================================
# 内部实现
# =========================================================

## CharacterStats 的牌堆含 CardInstance（RefCounted），JSON 序列化需要特殊处理
## 直接用 CharacterStats.export_save()/load_from_save() 处理基础数据
func _export_character_save() -> Dictionary:
	return RunManager.character_stats.export_save()