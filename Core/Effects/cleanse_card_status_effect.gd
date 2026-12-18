class_name CleanseCardStatusEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 驱散卡牌状态效果 (Demo 1.8-P2)
# params（extra_params）：
#   source      : hand | draw | discard | played | any
#   pick        : choose | random | top | all
#   count       : 张数
#   disposition : negative（默认）/ all
#   status_ids  : 可选数组，限定状态 id
# =========================================================

const CardStatusServiceScript := preload("res://Core/Cards/card_status_service.gd")
const CardStatusEffectUtilScript := preload("res://Core/Cards/card_status_effect_util.gd")


func execute(context: Dictionary) -> void:
	var source := str(params.get("source", "hand")).strip_edges().to_lower()
	var pick_mode := str(params.get("pick", "all")).strip_edges().to_lower()
	var count := _param_int(context, "count", 99)
	var disposition := str(params.get("disposition", "negative")).strip_edges().to_lower()
	var only_ids: Array = params.get("status_ids", [])
	if not (only_ids is Array):
		only_ids = []

	var candidates := CardStatusEffectUtilScript.collect(context, source)
	if candidates.is_empty():
		_append_log("驱散卡牌状态跳过：没有候选牌", "SKILL")
		return

	var chosen: Array = await CardStatusEffectUtilScript.pick(context, candidates, pick_mode, count)
	var removed := 0
	for card in chosen:
		if not (card is CardInstance):
			continue
		var to_remove: Array = []
		for st in card.statuses:
			if st == null or st.data == null:
				continue
			if not only_ids.is_empty() and not (st.data.id in only_ids):
				continue
			if disposition == "negative" and st.data.disposition != CardStatusData.Disposition.Negative:
				continue
			to_remove.append(st.data.id)
		for sid in to_remove:
			if CardStatusServiceScript.remove(card, sid):
				removed += 1

	_append_log("驱散卡牌状态：%d 个" % removed, "HAND")
