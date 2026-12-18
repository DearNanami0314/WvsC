class_name CorruptTraitHandler
extends EnemyTraitHandler

# =========================================================
# 腐化 (Demo 1.8-P1)
# 该敌人受伤后累计；玩家回合结束（净化之后）随机污染弃牌堆
# 延迟结算的原因：PlayerController 在 TURN_END 会净化全部腐蚀
# =========================================================

var _pending := 0
var _max_per_turn := 1


func setup(p_component, p_data: EnemyTraitData, p_params: Dictionary) -> void:
	super.setup(p_component, p_data, p_params)
	_max_per_turn = maxi(int(params.get("max_per_turn", 1)), 0)


func on_damage_taken(_source: String, _amount: int, final_amount: int, _damage_type: String) -> void:
	if final_amount <= 0 or _max_per_turn <= 0:
		return
	_pending = mini(_pending + 1, _max_per_turn)


func on_turn_end(side: int) -> void:
	if side != Phase.Side.PLAYER:
		return

	var count := mini(_pending, _max_per_turn)
	_pending = 0
	if count <= 0:
		return

	# 真死亡后不再结算（亡魂期间 is_dead 为 false，仍会结算）
	var life = get_life()
	if life != null and life.is_dead():
		return

	var dm = get_deck_manager()
	if dm == null:
		return
	var pile: Array = dm.discard_pile
	if pile.is_empty():
		return

	var candidates: Array = []
	for c in pile:
		if c is CardInstance and not c.corrupted:
			candidates.append(c)
	if candidates.is_empty():
		return

	var marked := 0
	for _i in range(mini(count, candidates.size())):
		var idx := RunManager.rand_int(candidates.size())
		var card = candidates[idx]
		candidates.remove_at(idx)
		if card is CardInstance:
			card.corrupted = true
			marked += 1

	if marked > 0:
		Events.append_battle_log("%s 腐化：%d 张弃牌被污染" % [get_owner_node().name, marked], "HAND")
