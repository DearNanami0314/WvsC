class_name SelfDamageEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 自我伤害效果 (Demo 1.8-P2)
# 职责：对玩家走正常伤害管线（可被护甲/闪避抵挡）
# params：
#   amount      : 伤害值
#   damage_type : 默认 slash
# 目标：context.targets（通常是玩家控制器）
# =========================================================


func execute(context: Dictionary) -> void:
	var amount := _param_int(context, "amount", 0)
	if amount <= 0:
		return
	var damage_type := DamageTypes.normalize(str(params.get("damage_type", DamageTypes.SLASH)))
	var targets: Array = _resolve_targets(context)
	if targets.is_empty() and context.get("player_controller") != null:
		targets = [context.player_controller]

	for target in targets:
		if not (target is Node):
			continue
		BattleAPI.deal_damage("card_status", target as Node, amount, damage_type)

	_append_log("自我伤害：%d (%s)" % [amount, damage_type], "DAMAGE")
