class_name CompanionController
extends Node

# =========================================================
# 随从战斗控制器 (Demo 1.8-P5)
# 职责：
#   - 在玩家回合结束、敌方行动之前执行当前随从的固定效果
#   - 解析随从目标（玩家 / 首个存活敌人 / 所有存活敌人）
# 说明：
#   - 不持有生命/牌/技能，只借用 EffectStack 执行一次效果序列
#   - 效果顺序与持有型卡牌一致：按配置顺序压栈，LIFO 结算
# =========================================================

const COMPANION_SERVICE := preload("res://Core/Companions/companion_service.gd")


# -------------------------
# 运行时引用
# -------------------------
var player_controller: Node = null
var battle_controller: Node = null


# =========================================================
# 初始化
# =========================================================

func setup(pc: Node, bc: Node) -> void:
	player_controller = pc
	battle_controller = bc


# =========================================================
# 公开接口
# =========================================================

## 玩家回合结束触发。返回实际执行的效果数量。
func trigger_player_turn_end() -> int:
	var stats = _stats()
	if stats == null:
		return 0
	var data = COMPANION_SERVICE.get_active(stats)
	if data == null:
		return 0

	var mode := str(data.target)
	var targets := _resolve_targets(mode)
	if mode != "player" and targets.is_empty():
		Events.append_battle_log("%s 没有可选目标" % data.companion_name, "COMPANION")
		return 0

	var context := {
		"source": "companion:%s" % str(data.id),
		"source_node": player_controller,
		"player_controller": player_controller,
		"deck_manager": player_controller.get("deck_manager") if player_controller != null else null,
		"hand_manager": player_controller.get("hand_manager") if player_controller != null else null,
		"character_stats": stats,
		"battle_controller": battle_controller,
		"targets": targets,
	}

	Events.append_battle_log("随从 %s 行动" % data.companion_name, "COMPANION")
	var count: int = await COMPANION_SERVICE.execute_turn_end(stats, context)
	if count <= 0:
		Log.d("[CompanionController] 随从没有可执行效果: %s" % str(data.id))
	return count


# =========================================================
# 内部实现
# =========================================================

func _stats():
	if player_controller != null and player_controller.get("character_stats") != null:
		return player_controller.character_stats
	if battle_controller != null and battle_controller.get("character_stats") != null:
		return battle_controller.character_stats
	return null


## player / single_enemy / all_enemies → 效果目标数组
func _resolve_targets(mode: String) -> Array:
	match mode:
		"player":
			return [player_controller] if player_controller != null else []
		"single_enemy":
			var alive := _alive_enemies()
			return [alive[0]] if not alive.is_empty() else []
		"all_enemies":
			return _alive_enemies()
		_:
			return [player_controller] if player_controller != null else []


func _alive_enemies() -> Array:
	var out: Array = []
	if battle_controller == null or not battle_controller.has_method("get_enemy_controllers"):
		return out
	for ctrl in battle_controller.get_enemy_controllers():
		if ctrl == null:
			continue
		var enemy_node = ctrl.get_parent()
		if enemy_node != null and not BattleQuery.is_dead(enemy_node):
			out.append(enemy_node)
	return out
