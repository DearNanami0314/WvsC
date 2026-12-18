class_name DefeatRule
extends Node

# =========================================================
# 胜负判定规则 (Demo 0.95 — 多敌人版)
# 规则：
#   - 监听 Events.player_died → 触发失败
#   - 监听 Events.enemy_died → 检查是否所有敌人已死亡，全灭则胜利
#   - 抽牌失败兜底 → 触发失败
# =========================================================

# -------------------------
# 常量
# -------------------------
enum BattleResultType { WIN, LOSE }

# -------------------------
# 运行时变量
# -------------------------
var battle_over: bool = false
var _total_enemy_count: int = 0
var _dead_enemy_indices: Array[int] = []


func _ready() -> void:
	Events.player_died.connect(_on_player_died)
	Events.enemy_died.connect(_on_enemy_died)
	Events.draw_failed.connect(_on_draw_failed)

	Log.d("[DefeatRule] 初始化完成（多敌人版）")


func set_enemy_count(count: int) -> void:
	_total_enemy_count = count
	Log.d("[DefeatRule] 敌人总数: %d" % _total_enemy_count)


## 战斗中途召唤的新敌人也计入全灭判定
func add_enemy() -> void:
	_total_enemy_count += 1
	Log.d("[DefeatRule] 敌人总数: %d" % _total_enemy_count)


func is_battle_over() -> bool:
	return battle_over


func force_lose(reason: String = "unknown") -> void:
	if battle_over:
		return
	Log.d("[DefeatRule] 触发失败：reason=%s" % reason)
	Events.append_battle_log("战斗失败触发：%s" % reason, "RESULT")
	_emit_lose_once()


## 强制胜利（控制台 victory 指令 / 调试用）
func force_win() -> void:
	if battle_over:
		return
	Log.d("[DefeatRule] 触发胜利（控制台 victory 指令）")
	Events.append_battle_log("战斗胜利触发（控制台指令）", "RESULT")
	_emit_win_once()


func _on_player_died() -> void:
	if battle_over:
		return
	Log.d("[DefeatRule] 玩家死亡 → 战斗失败")
	_emit_lose_once()


func _on_enemy_died(enemy_index: int) -> void:
	if battle_over:
		return
	if enemy_index in _dead_enemy_indices:
		return
	_dead_enemy_indices.append(enemy_index)
	Log.d("[DefeatRule] 敌方死亡: index=%d (%d/%d)" % [enemy_index, _dead_enemy_indices.size(), _total_enemy_count])

	# 全灭判定
	if _total_enemy_count > 0 and _dead_enemy_indices.size() >= _total_enemy_count:
		Log.d("[DefeatRule] 全部敌人死亡 → 战斗胜利")
		_emit_win_once()


func _on_draw_failed() -> void:
	force_lose("draw_failed")


func _emit_win_once() -> void:
	if battle_over:
		return
	battle_over = true
	var stack_trace = get_stack()
	Log.d("[DefeatRule] 战斗结束：胜利 (total_enemies=%d, dead=%s)" % [_total_enemy_count, str(_dead_enemy_indices)])
	Log.d("[DefeatRule] 调用栈:")
	for frame in stack_trace:
		Log.d("  → %s:%s @ %s()" % [frame.source, frame.line, frame.function])
	Events.append_battle_log("战斗结束：胜利", "RESULT")
	Events.battle_over_screen_requested.emit("Victorious!", BattleResultType.WIN)


func _emit_lose_once() -> void:
	if battle_over:
		return
	battle_over = true
	Log.d("[DefeatRule] 战斗结束：失败")
	Events.append_battle_log("战斗结束：失败", "RESULT")
	Events.battle_over_screen_requested.emit("Game Over!", BattleResultType.LOSE)
