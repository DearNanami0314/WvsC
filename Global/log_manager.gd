extends Node

# =========================================================
# 日志管理器 (Autoload: Log)
# 职责：统一管理简略/详细日志，支持游戏内 Log 面板和指令系统
# API：
#   Log.s(msg, category)       — 简略日志（关键事件）
#   Log.d(msg)                 — 详细日志（等价 print，同时存缓冲）
#   Log.s_batch(cat, msg)      — 批量简略（同 cat 连续调用合并）
#   Log.flush_batch(cat)       — 刷新批量
#   Log.flush_all_batches()    — 刷新所有批量
#   Log.command(text)          — 执行控制台指令
#   Log.register_command_context(node) — 注册指令上下文
# =========================================================

const MAX_ENTRIES := 500
const CommandProcessorScript = preload("res://Core/Debug/command_processor.gd")

# -------------------------
# 日志级别
# -------------------------
enum Level { SIMPLE, DETAIL }

# -------------------------
# 运行时状态
# -------------------------
var _simple_entries: Array = []
var _detail_entries: Array = []
var _batch_buffer: Dictionary = {}
var _command_context: Node = null
var _panel: Node = null

# -------------------------
# 信号
# -------------------------
signal log_updated
signal command_output(message: String)


func _ready() -> void:
	# 实例化 LogPanel 并挂到 root（跨场景持久）
	# 用 call_deferred 避免 autoload 初始化阶段 add_child 失败
	var panel_scene = load("res://Scenes/UI/log_panel.tscn")
	if panel_scene:
		var panel = panel_scene.instantiate()
		get_tree().root.call_deferred("add_child", panel)
	print("[LogManager] 初始化完成")
	# 测试文字：验证 Log 面板能正常显示
	s("hello world", "SYSTEM")
	s("Log 系统已就绪 — 按 Enter 打开/关闭面板，Tab 切换简略/详细", "SYSTEM")
	d("[LogManager] 详细日志通道测试：如果能看到这行，说明 Log.d() 工作正常")


# =========================================================
# 简略日志 — 关键事件（回合/技能/状态/伤害/死亡等）
# =========================================================

func s(message: String, category: String = "GENERAL") -> void:
	var entry := _make_entry(Level.SIMPLE, category, message)
	_simple_entries.append(entry)
	_detail_entries.append(entry)
	_trim()
	log_updated.emit()
	print("[%s] %s" % [category, message])


## 批量简略日志 — 同 category 连续调用合并，flush 时一次性输出
func s_batch(category: String, message: String) -> void:
	if _batch_buffer.has(category):
		_batch_buffer[category].count += 1
		_batch_buffer[category].last = message
	else:
		_batch_buffer[category] = {"first": message, "last": message, "count": 1}


## 刷新指定 category 的批量
func flush_batch(category: String) -> void:
	if not _batch_buffer.has(category):
		return
	var batch: Dictionary = _batch_buffer[category]
	_batch_buffer.erase(category)
	var msg: String = batch.first
	if batch.count > 1:
		msg = "%s (×%d)" % [batch.first, batch.count]
	s(msg, category)


## 刷新所有批量
func flush_all_batches() -> void:
	for cat in _batch_buffer.keys().duplicate():
		flush_batch(cat)


# =========================================================
# 详细日志 — 所有 print 输出
# =========================================================

func d(message: String) -> void:
	var entry := _make_entry(Level.DETAIL, "DEBUG", message)
	_detail_entries.append(entry)
	_trim()
	log_updated.emit()
	print(message)


# =========================================================
# 指令系统
# =========================================================

## 执行控制台指令
func command(text: String) -> void:
	d("> %s" % text)
	if _command_context == null:
		d("[Cmd] 未注册指令上下文")
		return
	var result: String = CommandProcessorScript.execute(text, _command_context)
	if not result.is_empty():
		d(result)


## 注册指令上下文（BattleController 调用）
func register_command_context(ctx: Node) -> void:
	_command_context = ctx
	d("[LogManager] 指令上下文已注册: %s" % str(ctx.name))


# =========================================================
# 查询接口（LogPanel 调用）
# =========================================================

func get_simple_entries() -> Array:
	return _simple_entries


func get_detail_entries() -> Array:
	return _detail_entries


func clear() -> void:
	_simple_entries.clear()
	_detail_entries.clear()
	log_updated.emit()


# =========================================================
# 内部实现
# =========================================================

func _make_entry(level: int, category: String, message: String) -> Dictionary:
	return {
		"timestamp": Time.get_time_string_from_unix_time(Time.get_unix_time_from_system()),
		"level": level,
		"category": category,
		"message": message,
	}


func _trim() -> void:
	if _simple_entries.size() > MAX_ENTRIES:
		_simple_entries = _simple_entries.slice(_simple_entries.size() - MAX_ENTRIES)
	if _detail_entries.size() > MAX_ENTRIES:
		_detail_entries = _detail_entries.slice(_detail_entries.size() - MAX_ENTRIES)
