class_name SimpleWeightAI
extends EnemyAIBase

# =========================================================
# 简单权重 AI（Day4-T5 MVP + P1 修复：继承 EnemyAIBase）
# 职责：在 attack / defend 两种动作间做确定性选择
# 规则：按 turn_index 映射到权重区间，不使用随机数，保证可复现
# =========================================================

var attack_weight: int = 3
var defend_weight: int = 1


func decide_action(context: Dictionary) -> String:
	var attack := maxi(attack_weight, 0)
	var defend := maxi(defend_weight, 0)
	var total := attack + defend

	if total <= 0:
		Log.d("[SimpleWeightAI] 权重均为0，回退 attack")
		return EnemyAIBase.ACTION_ATTACK

	var turn_index: int = int(context.get("enemy_turn_index", 0))
	var bucket := posmod(turn_index, total)
	# 使用基类常量（继承 EnemyAIBase 后）
	var action := EnemyAIBase.ACTION_ATTACK if bucket < attack else EnemyAIBase.ACTION_DEFEND

	Log.d("[SimpleWeightAI] 决策 action=%s, turn_index=%d, attack_weight=%d, defend_weight=%d, bucket=%d/%d" % [
		action,
		turn_index,
		attack,
		defend,
		bucket,
		total
	])

	return action
