class_name AmbushTraitHandler
extends EnemyTraitHandler

# =========================================================
# 突袭 (Demo 1.8-P1)
# 战斗开始时由 BattleController 询问是否需要额外行动
# 实际「摸牌 + 行动」由 BattleController 调用 EnemyController 完成
# =========================================================


func wants_pre_battle_action() -> bool:
	return true
