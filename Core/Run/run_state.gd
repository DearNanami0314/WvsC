class_name RunState
extends RefCounted

const _EnvironmentState := preload("res://Core/Environment/environment_state.gd")

# =========================================================
# 周目运行时状态 (Demo 1.0 / Demo 1.1 v2 重写)
# 职责：跟踪当前周目的流程进度 - phase / 节点 / 塔罗 / 已访问
#   - 由 RunManager 持有, 跨场景持久 (RefCounted)
#   - D7 (v2): 引入 enum RunPhase, 废弃 current_node_id=="" 判定周目完成的语义
#     塔罗 $tarot_reveal 会让 phase 转入 AWAITING 而非清空 current_node_id
#   - advance_to 识别 $-prefix 塔罗指令
#   - 持有 TarotState 跟踪塔罗牌堆状态
# 注: enum 用 RunPhase 避开与全局 class_name Phase (Core/Turn/phase.gd) 冲突
# =========================================================

# -------------------------
# 周目配置
# -------------------------
var run_config: RunConfig = null

# -------------------------
# 流程进度
# -------------------------
enum RunPhase {
	IN_NODE,                 # 正在执行某节点
	AWAITING_TAROT_REVEAL,   # 等待玩家点击牌堆翻下一张
	STAGE_TRANSITION,        # 关卡切换中(瞬间态)
	COMPLETE,                # 周目结束
}

var run_phase: int = RunPhase.AWAITING_TAROT_REVEAL   # RunPhase 值
var current_node_id: String = ""   # 当前节点 id; run_phase=IN_NODE 时有效
var visited_node_ids: Array[String] = []

# -------------------------
# 随机种子
# -------------------------
var run_seed: int = 0
## 种子原始文本（玩家输入，用于查看/复制）
var run_seed_text: String = ""
var rng: RandomNumberGenerator = null

# -------------------------
# 塔罗状态
# -------------------------
var tarot_state: TarotState = null

# -------------------------
# 商店状态（当前商店货架/售罄/刷新/删卡次数）
# 结构：{node_id, offers, rerolls_used, removes_used}
# -------------------------
var shop_state: Dictionary = {}

# -------------------------
# 天气 / 场地（跨战斗持久）
# -------------------------
var environment_state: EnvironmentState = _EnvironmentState.new()


# =========================================================
# 初始化
# =========================================================

## 从 RunConfig 初始化新周目
func init(config: RunConfig) -> void:
	if config == null:
		push_error("[RunState] init: config 为空")
		return
	run_config = config
	visited_node_ids.clear()
	shop_state.clear()
	environment_state.reset_to_defaults()
	# 新周目：默认随机种子（每局不同）；config.run_seed 非 0 时用固定种子（调试/复现）
	run_seed = config.run_seed if config.run_seed != 0 else _roll_seed()
	run_seed_text = config.run_seed_text if not config.run_seed_text.is_empty() else str(run_seed)
	rng = RandomNumberGenerator.new()
	rng.seed = run_seed
	current_node_id = config.start_node_id
	# v2 主路径: 走 stages → start_stage 初始化 → AWAITING_TAROT_REVEAL
	if not config.stages.is_empty():
		tarot_state = TarotState.new()
		var first_stage: TarotDeck = config.get_start_stage()
		if first_stage != null:
			tarot_state.start_stage(first_stage, run_seed, config.special_tarot_pool)
			run_phase = RunPhase.AWAITING_TAROT_REVEAL
			# D5: 首张 stage_start 自动翻 → 由 ExplorationManager 看到 AWAITING 后触发
			Log.d("[RunState] 周目初始化: %s (起点关=%s, 塔罗牌数=%d, seed=%d)" % [
				config.display_name,
				first_stage.deck_id,
				tarot_state.get_pending_count(),
				run_seed,
			])
			return
	# v1 fallback / stages 空: 用扁平 nodes 走 IN_NODE
	run_phase = RunPhase.IN_NODE
	Log.d("[RunState] 周目初始化 (v1 nodes 路径): %s (起点=%s, 节点数=%d, seed=%d)" % [
		config.display_name, current_node_id, config.get_node_count(), run_seed
	])


## 生成新周目随机种子（多熵源，避免同帧重复）
func _roll_seed() -> int:
	return RunSeed.roll()


## 从存档恢复
func load_from_save(save_data: Dictionary) -> void:
	current_node_id = str(save_data.get("current_node_id", ""))
	visited_node_ids.clear()
	for id in save_data.get("visited_node_ids", []):
		visited_node_ids.append(str(id))
	run_seed = int(save_data.get("run_seed", 0))
	run_seed_text = str(save_data.get("run_seed_text", ""))
	if run_seed_text.is_empty():
		run_seed_text = str(run_seed)
	rng = RandomNumberGenerator.new()
	rng.seed = run_seed
	# 恢复 RNG 状态（用字符串存避免 JSON 浮点精度丢失）
	var saved_rng_state := str(save_data.get("rng_state", ""))
	if not saved_rng_state.is_empty():
		rng.state = saved_rng_state.to_int()
	# 商店状态（没有则为空字典）
	shop_state = save_data.get("shop_state", {})
	# 天气/场地（旧存档没有 → 回到常态）
	environment_state = _EnvironmentState.from_dict(save_data.get("environment", {}))
	# v2: 恢复塔罗状态
	var tarot_data: Dictionary = save_data.get("tarot_state", {})
	if not tarot_data.is_empty() and run_config != null:
		tarot_state = TarotState.new()
		tarot_state.load_from_save(tarot_data, run_config, run_seed)
	# v2: 恢复 run_phase
	var saved_phase: int = int(save_data.get("run_phase", -1))
	if saved_phase >= 0 and saved_phase <= 3:
		run_phase = saved_phase
	else:
		# 旧存档无 run_phase 字段: 推断
		if current_node_id.is_empty():
			run_phase = RunPhase.AWAITING_TAROT_REVEAL if tarot_state != null else RunPhase.COMPLETE
		else:
			run_phase = RunPhase.IN_NODE
	Log.d("[RunState] 从存档恢复: phase=%d, current_node=%s" % [run_phase, current_node_id])


## 导出存档数据
func export_save() -> Dictionary:
	var data := {
		"run_phase": run_phase,
		"current_node_id": current_node_id,
		"visited_node_ids": visited_node_ids,
		"run_seed": run_seed,
		"run_seed_text": run_seed_text,
		"run_config_id": run_config.run_id if run_config else "",
		"rng_state": str(rng.state) if rng != null else "",
	}
	if tarot_state != null:
		data["tarot_state"] = tarot_state.export_save()
	if not shop_state.is_empty():
		data["shop_state"] = shop_state
	data["environment"] = environment_state.to_dict()
	return data


# =========================================================
# 天气 / 场地
# =========================================================

func set_environment(kind: int, id: String, duration: int = -2,
		mode: String = "replace", source: String = "") -> bool:
	return environment_state.set_environment(kind, id, duration, mode, source)


## 完整战斗轮 / 塔罗翻牌时调用；默认环境不 tick
func tick_environment(reason: String = "") -> void:
	environment_state.tick_all(reason)


# =========================================================
# 节点查询
# =========================================================

## 按 ID 查找节点
func get_node_by_id(node_id: String) -> ExploreNodeBase:
	if run_config == null:
		push_error("[RunState] run_config 为空")
		return null
	return run_config.get_node_by_id(node_id)

## 获取当前节点 (run_phase=IN_NODE 时有效)
func get_current_node() -> ExploreNodeBase:
	if run_phase != RunPhase.IN_NODE:
		return null
	return get_node_by_id(current_node_id)

## 是否还有当前节点
func has_current_node() -> bool:
	return run_phase == RunPhase.IN_NODE and not current_node_id.is_empty()


# =========================================================
# Phase 查询 (D7 不再用空串判断)
# =========================================================

## 周目是否完成
func is_complete() -> bool:
	return run_phase == RunPhase.COMPLETE

## 是否在等玩家翻牌
func is_awaiting_tarot_reveal() -> bool:
	return run_phase == RunPhase.AWAITING_TAROT_REVEAL

## 是否正在执行节点
func is_in_node() -> bool:
	return run_phase == RunPhase.IN_NODE


# =========================================================
# 流程推进
# =========================================================

## 推进到指定节点
## node_id 可以是: 真实节点 id / "$tarot_reveal" / "$stage_end" / "$run_end"
func advance_to(node_id: String) -> void:
	if node_id.begins_with("$"):
		_handle_tarot_directive(node_id)
		return
	# 真实节点推进
	if not current_node_id.is_empty():
		visited_node_ids.append(current_node_id)
	current_node_id = node_id
	run_phase = RunPhase.IN_NODE
	Log.d("[RunState] advance_to 节点: %s (visited=%d)" % [node_id, visited_node_ids.size()])


## 内部: 处理塔罗指令串
func _handle_tarot_directive(d: String) -> void:
	if d == "$tarot_reveal":
		# 组末节点完成: 当前牌消化, 等玩家翻下一张
		if tarot_state != null:
			tarot_state.consume_current()
		current_node_id = ""
		run_phase = RunPhase.AWAITING_TAROT_REVEAL
		Log.d("[RunState] $tarot_reveal: 当前牌消化完, 进入 AWAITING_TAROT_REVEAL")
		return
	if d == "$stage_end":
		if tarot_state == null or run_config == null:
			run_phase = RunPhase.COMPLETE
			Log.d("[RunState] $stage_end: tarot_state/run_config 空, 周目结束")
			return
		var next_idx: int = tarot_state.current_stage_index + 1
		if next_idx >= run_config.stages.size():
			run_phase = RunPhase.COMPLETE
			current_node_id = ""
			Log.d("[RunState] $stage_end: 已是末关, 周目结束")
		else:
			run_phase = RunPhase.STAGE_TRANSITION
			var next_stage: TarotDeck = run_config.stages[next_idx]
			tarot_state.current_stage_index = next_idx
			tarot_state.start_stage(next_stage, run_seed, run_config.special_tarot_pool)
			run_phase = RunPhase.AWAITING_TAROT_REVEAL
			Log.d("[RunState] $stage_end: 推进到关 %s" % next_stage.deck_id)
		return
	if d == "$run_end":
		run_phase = RunPhase.COMPLETE
		current_node_id = ""
		Log.d("[RunState] $run_end: 周目结束")
		return
	push_warning("[RunState] 未知塔罗指令: %s" % d)


## 是否已访问过节点
func has_visited(node_id: String) -> bool:
	return node_id in visited_node_ids