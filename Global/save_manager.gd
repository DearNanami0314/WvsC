extends Node

# =========================================================
# 存档管理器 (Autoload: SaveManager)
# 职责：存/读/删存档，单槽位设计
#   存档时机：每进入一个探索/战斗节点时自动存档
#   读档时机：游戏启动时有存档则自动恢复
#
# 存档结构 (v2 Demo 1.1):
#   {
#     "save_version": 2,
#     "timestamp": "2026-07-10T12:30:00",
#     "run_config_id": "demo_run",
#     "run_state": { run_phase, current_node_id, visited_node_ids, run_seed, tarot_state },
#     "character_stats": { id, hp, draw_pile, ... }
#   }
#
# D8 (Demo 1.1 v2): save_version 字段（版本不兼容即删档, 不做向后数据迁移）
#   v1 字段名 "version" 改 "save_version" 以更明确语义
# 详见 设计文档 §9.2
# =========================================================

const SAVE_PATH := "user://save.json"
const SAVE_VERSION := 2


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

	Log.d("[SaveManager] FileAccess.open(WRITE)...")
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		Log.d("[SaveManager] 存档失败：无法写入文件 (%s)" % SAVE_PATH)
		return false

	Log.d("[SaveManager] store_string...")
	file.store_string(json_string)
	file.close()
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
		Log.s("存档损坏 (JSON 解析失败), 删除旧存档", "SYSTEM")
		delete_save()
		return {}

	var data = json.data
	if data == null or not (data is Dictionary):
		Log.d("[SaveManager] 读档失败：数据不是 Dictionary")
		delete_save()
		return {}

	# D8: 版本检查 (优先 save_version, 兼容旧版 "version" 字段)
	var ver: int = int(data.get("save_version", data.get("version", 0)))
	if ver != SAVE_VERSION:
		Log.s("存档版本不兼容 (expected=%d, got=%d), 删除旧存档" % [SAVE_VERSION, ver], "SYSTEM")
		delete_save()
		return {}

	Log.d("[SaveManager] 读档成功: phase=%d 节点=%s" % [
		int(data.get("run_state", {}).get("run_phase", -1)),
		data.get("run_state", {}).get("current_node_id", "?")
	])
	return data


## 是否有存档
func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


## 删除存档
func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(SAVE_PATH)
		Log.d("[SaveManager] 存档已删除")
		Log.s("存档已删除", "SYSTEM")


## 从存档恢复周目（RunManager._ready 调用）
func restore_from_save() -> bool:
	if not has_save():
		return false

	var save_data := load_game()
	if save_data.is_empty():
		return false

	# 用 run_config_id 重建配置（当前只有 test_run，所以直接用 _start_test_run 的配置）
	var config := _build_run_config(save_data.get("run_config_id", ""))
	if config == null:
		Log.d("[SaveManager] 读档失败：无法重建 run_config")
		return false

	# 恢复 run_state
	RunManager.run_state = RunState.new()
	RunManager.run_state.run_config = config
	RunManager.run_state.load_from_save(save_data["run_state"])

	# 恢复 character_stats
	RunManager.character_stats = CharacterStats.new()
	RunManager.character_stats.init_from_data(config.character_data)
	_load_character_save(save_data["character_stats"])

	Log.d("[SaveManager] 周目已从存档恢复: 节点=%s" % RunManager.run_state.current_node_id)
	Log.s("存档已加载: 节点=%s" % RunManager.run_state.current_node_id, "SYSTEM")
	return true


# =========================================================
# 内部实现
# =========================================================

## CharacterStats 的牌堆含 CardInstance（RefCounted），JSON 序列化需要特殊处理
## 直接用 CharacterStats.export_save()/load_from_save() 处理基础数据
## 牌堆数据在战斗结束时已同步，但存档保存的是节点入口状态
func _export_character_save() -> Dictionary:
	return RunManager.character_stats.export_save()


func _load_character_save(data: Dictionary) -> void:
	RunManager.character_stats.load_from_save(data)


## 重建 RunConfig（当前只有 Demo 周目，未来可从 .tres 加载）
func _build_run_config(run_id: String) -> RunConfig:
	# 复用 RunManager._start_test_run 的配置逻辑
	# 通过调用 RunManager 内部方法获取
	# 但 _start_test_run 是私有的，且会创建新的 run_state
	# 所以这里直接调用 RunManager 的公开方法
	# 当前简化：让 RunManager 负责重建配置，SaveManager 只负责数据读写
	return null  # 交给 RunManager 处理