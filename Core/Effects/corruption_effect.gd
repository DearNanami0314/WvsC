class_name CorruptionEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 腐蚀效果 (Demo 0.95)
# 职责：随机标记玩家手牌中的卡牌为腐蚀状态
# params 约定：
#   - amount: int    # 标记张数，默认 1
# 调用链：execute → BattleAPI → DeckManager.mark_corrupted()
# =========================================================


func execute(context: Dictionary) -> void:
	var amount: int = int(params.get("amount", 1))
	if amount <= 0:
		return

	var deck_mgr: Node = context.get("deck_manager") as Node
	if deck_mgr == null:
		_append_log("腐蚀效果跳过：缺少 deck_manager")
		return

	if not deck_mgr.has_method("get_hand_manager"):
		_append_log("腐蚀效果跳过：deck_manager 没有 get_hand_manager")
		return

	var hand_mgr: Node = deck_mgr.get_hand_manager()
	if hand_mgr == null or not hand_mgr.has_method("get_cards"):
		_append_log("腐蚀效果跳过：无法获取手牌管理器")
		return

	var pool: Array = []
	for card in hand_mgr.get_cards():
		if card is CardInstance and not card.corrupted:
			pool.append(card)
	if pool.is_empty():
		_append_log("腐蚀效果跳过：没有可腐蚀的手牌")
		return

	var marked := 0
	for _i in range(mini(amount, pool.size())):
		var idx := RunManager.rand_int(pool.size())
		var card = pool[idx]
		pool.remove_at(idx)
		card.corrupted = true
		marked += 1

	_append_log("腐蚀效果：请求=%d, 实际标记=%d" % [amount, marked])
