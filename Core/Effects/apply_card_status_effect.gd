class_name ApplyCardStatusEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 施加卡牌状态效果 (Demo 1.8-P2)
# params（extra_params）：
#   status_id : 卡牌状态 id
#   source    : hand | draw | discard | played | any
#   pick      : choose | random | top | all
#   count     : 张数（支持 count_expr）
#   duration  : 可选覆盖 until_discard / end_of_battle / until_rest / permanent / until_turn_end
#   stacks    : 层数（默认 1）
# =========================================================

const CardStatusServiceScript := preload("res://Core/Cards/card_status_service.gd")
const CardStatusEffectUtilScript := preload("res://Core/Cards/card_status_effect_util.gd")
const CardTransformScript := preload("res://Core/Cards/card_transform.gd")


func execute(context: Dictionary) -> void:
	var status_id := str(params.get("status_id", "")).strip_edges()
	var registry = _get_registry()
	if registry == null:
		_append_log("施加卡牌状态失败：注册表未生成", "SYSTEM")
		return
	var data = registry.get_entry(status_id)
	if not (data is CardStatusData):
		_append_log("施加卡牌状态失败：未知状态 '%s'" % status_id, "SYSTEM")
		return

	var source := str(params.get("source", "hand")).strip_edges().to_lower()
	var pick_mode := str(params.get("pick", "random")).strip_edges().to_lower()
	var count := _param_int(context, "count", 1)
	var stacks := maxi(_param_int(context, "stacks", 1), 1)
	var duration := CardTransformScript.duration_from_string(
		str(params.get("duration", data.duration_default))
	)
	var source_label := str(params.get("source_label", "card_status"))

	var candidates := CardStatusEffectUtilScript.collect(context, source)
	if candidates.is_empty():
		_append_log("施加卡牌状态跳过：没有候选牌 (source=%s)" % source, "SKILL")
		return

	var chosen: Array = await CardStatusEffectUtilScript.pick(context, candidates, pick_mode, count)
	if chosen.is_empty():
		_append_log("施加卡牌状态取消：未选择牌", "SKILL")
		return

	var applied := 0
	for card in chosen:
		if CardStatusServiceScript.apply(card, data, duration, stacks, source_label):
			applied += 1
			_append_log("卡牌状态: %s ← %s (%s)" % [
				card.get_short_text() if card is CardData else "?",
				data.status_name,
				CardTransformScript.duration_to_string(duration),
			], "HAND")

	_append_log("施加卡牌状态：%s ×%d → %d/%d 张" % [data.status_name, stacks, applied, chosen.size()])


static func _get_registry():
	var path := "res://Generated/card_status_registry.gd"
	return load(path) if ResourceLoader.exists(path) else null
