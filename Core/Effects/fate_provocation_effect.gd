class_name FateProvocationEffect
extends BaseEffect

# =========================================================
# 命运线的挑拨（纺锤体）
# 其他带 fate_convergence 的存活眷属：
#   - 手牌中相同花色的牌（≥2 张）点数统一，使其可组成对子
#   - 威势 +2（施法者自身除外）
# params（extra_params，可选）：
#   kin_trait / might_bonus / exclude_self
# =========================================================

const KIN_TRAIT_DEFAULT := "fate_convergence"


func execute(context: Dictionary) -> void:
	var bc = context.get("battle_controller")
	if bc == null or not bc.has_method("get_enemy_controllers"):
		_append_log("命运线的挑拨跳过：缺少 battle_controller", "SYSTEM")
		return
	var self_ctrl = context.get("enemy_controller")
	var kin_trait := str(params.get("kin_trait", KIN_TRAIT_DEFAULT))
	var might_bonus := int(params.get("might_bonus", 2))
	var exclude_self := bool(params.get("exclude_self", true))
	var affected := 0

	for ctrl in bc.get_enemy_controllers():
		if ctrl == null:
			continue
		if exclude_self and self_ctrl != null and ctrl == self_ctrl:
			continue
		var owner_node: Node = ctrl.get_parent()
		var life = owner_node.get_node_or_null("LifeComponent")
		if life != null and life.is_dead():
			continue
		var trait_comp = owner_node.get_node_or_null("EnemyTraitComponent")
		if trait_comp == null or not trait_comp.has_trait(kin_trait):
			continue
		affected += 1
		var changed := _pair_same_suit_cards(ctrl)
		if changed and ctrl.has_method("replan"):
			await ctrl.replan()
		if might_bonus > 0 and ctrl.has_method("add_might_bonus"):
			ctrl.add_might_bonus(might_bonus)
		var data: EnemyData = ctrl.get_enemy_data() if ctrl.has_method("get_enemy_data") else null
		var cname: String = str(data.enemy_name) if data != null else owner_node.name
		Events.append_battle_log("命运线的挑拨：%s 的相同花色牌化为对子，威势 +%d" % [cname, might_bonus], "TURN")

	_append_log("命运线的挑拨：影响眷属 %d 只" % affected)


func _pair_same_suit_cards(ctrl) -> bool:
	if ctrl == null or not ctrl.has_method("get_planned_hand"):
		return false
	var hand: Array = ctrl.get_planned_hand()
	if hand.size() < 2:
		return false
	var by_suit := {}
	for c in hand:
		if c is CardData:
			var suit := int((c as CardData).suit)
			if not by_suit.has(suit):
				by_suit[suit] = []
			by_suit[suit].append(c)
	var changed := false
	for suit in by_suit.keys():
		var group: Array = by_suit[suit]
		if group.size() < 2:
			continue
		var target_rank: int = int((group[0] as CardData).rank)
		for c in group:
			if int((c as CardData).rank) != target_rank:
				(c as CardData).rank = target_rank
				changed = true
	return changed
