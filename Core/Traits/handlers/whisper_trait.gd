class_name WhisperTraitHandler
extends EnemyTraitHandler

# =========================================================
# 低语 (Demo 1.8-P1)
# 玩家回合开始时，弃掉玩家抽牌堆顶 N 张牌（进入弃牌堆）
# =========================================================


func on_turn_start(side: int) -> void:
	if side != Phase.Side.PLAYER:
		return
	var amount := int(params.get("amount", 1))
	if amount <= 0:
		return

	var dm = get_deck_manager()
	if dm == null:
		return

	var moved := 0
	for _i in range(amount):
		if dm.draw_pile.is_empty():
			break
		var card = dm.draw_pile.pop_front()
		dm.discard_card(card, "whisper")
		moved += 1

	if moved > 0:
		Events.append_battle_log("%s 低语：弃掉抽牌堆 %d 张" % [get_owner_node().name, moved], "HAND")
