class_name CardStatusEffectUtil
extends RefCounted

# =========================================================
# 卡牌状态效果的候选/选择工具 (Demo 1.8-P2)
# 供 apply_card_status / cleanse_card_status 共用
# source：hand / draw / discard / played / any
# pick：choose / random / top / all
# =========================================================


static func collect(context: Dictionary, source: String) -> Array:
	var out: Array = []
	match source:
		"hand":
			out = _hand_cards(context)
		"draw":
			out = _pile(context, "draw_pile")
		"discard":
			out = _pile(context, "discard_pile")
		"played":
			var played = context.get("cards", [])
			if played is Array:
				out = played.duplicate()
		"any":
			var seen := {}
			for arr in [_hand_cards(context), _pile(context, "draw_pile"), _pile(context, "discard_pile")]:
				for c in arr:
					if c == null:
						continue
					var key := str(c.instance_id) if c is CardInstance and not c.instance_id.is_empty() else str(c.id)
					if seen.has(key):
						continue
					seen[key] = true
					out.append(c)
		_:
			return []

	var filtered: Array = []
	for c in out:
		if c == null:
			continue
		if c is CardData and c.is_joker():
			continue
		filtered.append(c)
	return filtered


static func pick(context: Dictionary, candidates: Array, pick_mode: String, count: int) -> Array:
	if candidates.is_empty() or count <= 0:
		return []
	var n := mini(count, candidates.size())
	match pick_mode:
		"all":
			return candidates.duplicate()
		"top":
			return candidates.slice(0, n)
		"random":
			var shuffled := candidates.duplicate()
			RunManager.shuffle_array(shuffled)
			return shuffled.slice(0, n)
		_:
			return await _choose(candidates, n, str(context.get("source", "")))


static func _hand_cards(context: Dictionary) -> Array:
	var hm = context.get("hand_manager")
	if hm == null and context.get("player_controller") != null:
		hm = context.player_controller.get("hand_manager")
	if hm == null or not hm.has_method("get_cards"):
		return []
	var played = context.get("cards", [])
	var out: Array = []
	for c in hm.get_cards():
		if c == null:
			continue
		if played is Array and played.has(c):
			continue
		out.append(c)
	return out


static func _pile(context: Dictionary, field: String) -> Array:
	var dm = context.get("deck_manager")
	if dm == null and context.get("player_controller") != null:
		dm = context.player_controller.get("deck_manager")
	if dm == null:
		return []
	var p = dm.get(field)
	return p.duplicate() if p is Array else []


static func _choose(candidates: Array, n: int, source: String) -> Array:
	var options: Array = []
	for i in range(candidates.size()):
		var card = candidates[i]
		var label := "?"
		if card is CardData:
			label = "%s %s" % [card.get_short_text(), card.display_name]
		options.append({
			"id": str(i),
			"label": label,
			"enabled": true,
			"payload": card,
		})
	var request := {
		"title": "选择卡牌",
		"prompt": "选择 %d 张" % n,
		"mode": "multi" if n > 1 else "single",
		"min": n,
		"max": n,
		"cancelable": false,
		"ui": "hand_select" if source == "hand" else "overlay",
		"options": options,
	}
	var result: Dictionary = await ChoiceService.request_choice(request)
	var picked: Array = result.get("payloads", [])
	var filtered: Array = []
	for c in picked:
		if c is CardData and not c.is_joker():
			filtered.append(c)
	return filtered.slice(0, n)
