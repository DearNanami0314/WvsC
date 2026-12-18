class_name DiscardEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 弃牌效果 (Demo 0.9)
# 职责：从手牌中移除 amount 张牌并置入弃牌堆
# 依赖：context.hand_manager + context.deck_manager
# 约定：由 PlayerLifeComponent 创建并推入 EffectStack
# =========================================================


func execute(context: Dictionary) -> void:
	var amount: int = _param_int(context, "amount", 1)
	var source: String = str(params.get("source", "damage"))
	var random: bool = bool(params.get("random", false))
	if amount <= 0:
		return

	# 可选：target_scope=targets 时按技能目标弃牌。
	# 怪物没有手牌，目标为怪物时统一从威势（planned might）弃。
	var scope := str(params.get("target_scope", "self")).strip_edges().to_lower()
	if scope == "targets" or scope == "skill":
		await _discard_targets(context, amount, source, random)
		return

	var hand_manager = _get_hand_manager(context)
	var deck_manager = _get_deck_manager(context)
	if hand_manager == null or deck_manager == null:
		_append_log("弃牌效果：缺少 hand_manager 或 deck_manager")
		return

	var cards_snapshot: Array = hand_manager.get_cards().duplicate()
	if random:
		RunManager.shuffle_array(cards_snapshot)
	var count := mini(amount, cards_snapshot.size())

	for i in range(count):
		hand_manager.remove_card(cards_snapshot[i])
		deck_manager.discard_card(cards_snapshot[i], source)

	_append_log("弃牌: %d/%d (source=%s, random=%s)" % [count, amount, source, str(random)])


func _discard_targets(context: Dictionary, amount: int, source: String, random: bool) -> void:
	var targets := _resolve_targets(context)
	var total := 0
	for target in targets:
		var ctrl = _enemy_controller_of(target)
		if ctrl != null:
			if ctrl.has_method("discard_might"):
				total += await ctrl.discard_might(amount, random)
			elif ctrl.has_method("discard_planned"):
				total += await ctrl.discard_planned(amount, random)
			continue
		if target is Node:
			var hm = target.get("hand_manager")
			var dm = target.get("deck_manager")
			if hm == null:
				hm = _get_hand_manager(context)
			if dm == null:
				dm = _get_deck_manager(context)
			if hm != null and dm != null:
				var cards: Array = hm.get_cards().duplicate()
				if random:
					RunManager.shuffle_array(cards)
				for i in range(mini(amount, cards.size())):
					hm.remove_card(cards[i])
					dm.discard_card(cards[i], source)
					total += 1
	_append_log("按目标弃牌: %d 张（source=%s）" % [total, source])


func _enemy_controller_of(target):
	if target == null:
		return null
	if target.has_method("discard_might"):
		return target
	if target.has_method("discard_planned"):
		return target
	if target is Node:
		var ctrl = (target as Node).get_node_or_null("EnemyController")
		if ctrl != null:
			return ctrl
		var parent = (target as Node).get_parent()
		if parent != null:
			return parent.get_node_or_null("EnemyController")
	return null
