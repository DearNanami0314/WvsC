class_name ToughTraitHandler
extends EnemyTraitHandler

# =========================================================
# 强韧 (Demo 1.8-P1)
# 该敌人回合结束时，自身负面状态额外衰减 N 层
# =========================================================


func on_turn_end(side: int) -> void:
	if side != Phase.Side.ENEMY:
		return
	var sc = get_status_component()
	if sc == null or not sc.has_method("get_statuses"):
		return

	var amount := int(params.get("amount", 1))
	if amount <= 0:
		return

	var to_remove: Array = []
	var changed := false
	for st in sc.get_statuses():
		if st.data == null:
			continue
		# 词条来源的状态是永久被动标签，不受强韧影响
		if str(st.source_id).begins_with("trait:"):
			continue
		# 卡牌「持有时」提供的状态由重算维护，不在这里衰减
		if str(st.source_id).begins_with("cardstatus:hand:"):
			continue
		if st.data.disposition != StatusData.Disposition.NEGATIVE:
			continue
		# 与普通衰减一致：delay > 0 时本次跳过并消耗 1 点 delay
		if st.decay_delay > 0:
			st.decay_delay -= 1
			continue
		var prev: int = st.current_stacks
		st.current_stacks = maxi(prev - amount, 0)
		if st.current_stacks != prev:
			changed = true
		if st.current_stacks == 0:
			to_remove.append(st)

	for st in to_remove:
		sc.remove_status(st)
	if changed:
		sc.notify_changed()
		Events.append_battle_log("%s 强韧：负面状态额外衰减" % get_owner_node().name, "STATUS")
