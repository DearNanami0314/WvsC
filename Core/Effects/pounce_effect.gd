class_name PounceEffect
extends BaseEffect

# =========================================================
# 扑击：先造成一次钝击伤害；若目标未被护盾挡下，
# 场上其他同类型怪物按顺序各对同一目标造成一次穿刺伤害。
# params:
#   amount / amount_expr               第一段伤害（默认 1）
#   damage_type                        第一段伤害类型（默认 blunt 钝击）
#   ally_amount / ally_amount_expr     每只同类型怪追击伤害（默认 1）
#   ally_damage_type                   追击伤害类型（默认 pierce 穿刺）
# =========================================================


func execute(context: Dictionary) -> void:
	var target = BattleQuery.main_target(context)
	if not (target is Node):
		return

	var amount := _param_int(context, "amount", 1)
	if amount <= 0:
		return
	var damage_type := DamageTypes.normalize(str(params.get("damage_type", DamageTypes.BLUNT)))
	var is_player: bool = target == context.get("player_controller")

	# 无战斗记录时退回“伤害前护盾是否足够”的预判；有记录时读实际结算结果
	var had_block := BattleQuery.block(target) >= amount
	var source := _get_source_label(context)
	await _hit(context, source, target, amount, damage_type, is_player)
	var landed := _damage_landed(context, source, target, not had_block)
	_append_log("扑击：第一段 %d 点%s伤害，目标%s。" % [
		amount, DamageTypes.display_name(damage_type), "未格挡" if landed else "已格挡",
	], "DAMAGE")

	if not landed:
		return
	if not is_player and BattleQuery.is_dead(target):
		return

	var ally_amount := _param_int(context, "ally_amount", 1)
	var ally_type := DamageTypes.normalize(str(params.get("ally_damage_type", DamageTypes.PIERCE)))
	var allies := BattleQuery.same_type_enemies(context, true)
	for ctrl in allies:
		if not (ctrl is Node):
			continue
		var ally_source := _source_of(ctrl)
		await _hit(context, ally_source, target, ally_amount, ally_type, is_player)
		_append_log("扑击：%s 追击 %d 点%s伤害。" % [
			ally_source, ally_amount, DamageTypes.display_name(ally_type),
		], "DAMAGE")


func _hit(context: Dictionary, source: String, target: Node, amount: int, damage_type: String, is_player: bool) -> void:
	if is_player:
		await BattleAPI.player_take_damage_async(source, amount, damage_type)
	else:
		BattleAPI.deal_damage(source, target, amount, damage_type)


## 读取战斗记录：本次第一段是否实际造成生命伤害（final_amount > 0）
func _damage_landed(context: Dictionary, source: String, target: Node, fallback: bool) -> bool:
	var log := BattleQuery.battle_log_of(context)
	if log == null:
		return fallback
	var entries := log.entries_this_turn("damage_dealt")
	for i in range(entries.size() - 1, -1, -1):
		var p: Dictionary = entries[i].get("params", {})
		if str(p.get("target", "")) != target.name:
			continue
		if not source.is_empty() and str(p.get("source", "")) != source:
			continue
		return int(p.get("final_amount", 0)) > 0
	return fallback


func _source_of(ctrl: Node) -> String:
	var idx = ctrl.get("_enemy_index")
	if idx == null:
		idx = 0
	return "enemy_%d" % int(idx)
