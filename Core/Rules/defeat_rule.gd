class_name DefeatRule
extends Node

# =========================================================
# 胜负判定规则 (Demo 0.8)
# 规则：
#   - 监听 Events.player_died → 触发失败
#   - 监听 Events.enemy_died → 触发胜利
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


func _ready() -> void:
	Events.player_died.connect(_on_player_died)
	Events.enemy_died.connect(_on_enemy_died)
	Events.draw_failed.connect(_on_draw_failed)

	print("[DefeatRule] 初始化完成（监听 LifeComponent 死亡信号）")


func is_battle_over() -> bool:
	return battle_over


func force_lose(reason: String = "unknown") -> void:
	if battle_over:
		return
	print("[DefeatRule] 触发失败：reason=%s" % reason)
	Events.append_battle_log("战斗失败触发：%s" % reason)
	_emit_lose_once()


func _on_player_died() -> void:
	if battle_over:
		return
	print("[DefeatRule] 玩家死亡 → 战斗失败")
	_emit_lose_once()


func _on_enemy_died() -> void:
	if battle_over:
		return
	print("[DefeatRule] 敌方死亡 → 战斗胜利")
	_emit_win_once()


func _on_draw_failed() -> void:
	force_lose("draw_failed")


func _emit_win_once() -> void:
	if battle_over:
		return
	battle_over = true
	print("[DefeatRule] 战斗结束：胜利")
	Events.append_battle_log("战斗结束：胜利")
	Events.battle_over_screen_requested.emit("Victorious!", BattleResultType.WIN)


func _emit_lose_once() -> void:
	if battle_over:
		return
	battle_over = true
	print("[DefeatRule] 战斗结束：失败")
	Events.append_battle_log("战斗结束：失败")
	Events.battle_over_screen_requested.emit("Game Over!", BattleResultType.LOSE)
