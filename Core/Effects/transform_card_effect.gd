class_name TransformCardEffect
extends "res://Core/Effects/effect_base.gd"

# =========================================================
# 变牌效果 (Demo 1.7.2)
# 职责：改变手牌/抽牌堆/弃牌堆/本次打出牌的点数、花色，或整张替换
#
# params（CSV 的 extra_params）：
#   source   : hand | draw | discard | any | played
#   pick     : choose | random | top | all
#   count    : 张数（支持 count_expr）
#   mode     : set_rank | set_suit | rank_delta | become | copy_rank
#   rank     : set_rank 目标点数（1..13，越界循环）
#   suit     : set_suit 目标花色（Spade/Heart/Club/Diamond 或 choose）
#   delta    : rank_delta 增减值（越界循环）
#   card_id  : become 目标卡 id（不能是大小王）
#   ref      : copy_rank 参照（hand_first_excluding_played）
#   duration : until_discard | end_of_battle | until_rest | permanent
#
# 注意：source=hand / any 会排除 context.cards（本次打出的牌）。
# =========================================================

const CardTransformScript := preload("res://Core/Cards/card_transform.gd")
const CardTransformServiceScript := preload("res://Core/Cards/card_transform_service.gd")


func execute(context: Dictionary) -> void:
	var source := str(params.get("source", "hand")).strip_edges().to_lower()
	var pick := str(params.get("pick", "choose")).strip_edges().to_lower()
	var count := _param_int(context, "count", 1)
	if count <= 0:
		count = 1
	var mode := str(params.get("mode", "set_suit")).strip_edges().to_lower()
	var duration := CardTransformScript.duration_from_string(
		str(params.get("duration", "until_discard"))
	)
	var source_label := str(params.get("source_label", "transform_card"))

	# copy_rank：先解析参照牌点数（只解析一次）
	var copy_rank := -1
	if mode == "copy_rank":
		copy_rank = _resolve_copy_rank(context)
		if copy_rank < 0:
			_append_log("变牌取消：copy_rank 找不到参照牌", "SKILL")
			return

	var candidates := _collect_candidates(context, source)
	if candidates.is_empty():
		_append_log("变牌跳过：没有可选牌（source=%s）" % source, "SKILL")
		return

	# 花色只问一次，供所有选中的牌共用
	var suit_value := -1
	if mode == "set_suit":
		var suit_param := str(params.get("suit", "SPADE")).strip_edges()
		if suit_param.to_lower() == "choose":
			suit_value = await _choose_suit()
			if suit_value < 0:
				_append_log("变牌取消：未选择花色", "SKILL")
				return
		else:
			suit_value = _parse_suit(suit_param)
			if suit_value < 0:
				_append_log("变牌失败：非法花色 '%s'" % suit_param, "SYSTEM")
				return

	var chosen: Array = []
	match pick:
		"all":
			chosen = candidates
		"top":
			chosen = candidates.slice(0, mini(count, candidates.size()))
		"random":
			var shuffled := candidates.duplicate()
			RunManager.shuffle_array(shuffled)
			chosen = shuffled.slice(0, mini(count, shuffled.size()))
		_:
			chosen = await _choose_cards(candidates, count, source)

	if chosen.is_empty():
		_append_log("变牌取消：未选择牌", "SKILL")
		return

	var applied := 0
	for card in chosen:
		var t = _make_transform(mode, duration, suit_value, copy_rank, source_label)
		if t == null:
			continue
		if CardTransformServiceScript.apply(card, t):
			applied += 1
			var short: String = "?"
			if card is CardData:
				short = card.get_short_text()
			_append_log("变牌: %s → %s (%s)" % [
				short,
				CardTransformScript.kind_to_string(t.kind),
				CardTransformScript.duration_to_string(t.duration),
			], "SKILL")

	if applied == 0:
		_append_log("变牌：没有成功应用（目标可能是大小王）", "SYSTEM")
		return

	# 敌方威势牌：重算行动计划并刷新卡条
	if source == "enemy" or source == "all_enemies":
		for ctrl in _enemy_controllers(context, source):
			if ctrl.has_method("replan"):
				await ctrl.replan()


# =========================================================
# 候选
# =========================================================

func _collect_candidates(context: Dictionary, source: String) -> Array:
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
		"enemy", "all_enemies":
			for ctrl in _enemy_controllers(context, source):
				if ctrl.has_method("get_planned_hand"):
					out.append_array(ctrl.get_planned_hand())
		_:
			_append_log("变牌跳过：未知 source '%s'" % source, "SYSTEM")

	# 过滤大小王
	var filtered: Array = []
	for c in out:
		if c == null:
			continue
		if c is CardData and c.is_joker():
			continue
		filtered.append(c)
	return filtered


## 手牌候选：排除本次打出的牌（主动牌/技能结算时它们仍留在手牌里）
func _hand_cards(context: Dictionary) -> Array:
	var hm = _get_hand_manager(context)
	if hm == null:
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


## copy_rank 参照牌点数
func _resolve_copy_rank(context: Dictionary) -> int:
	var ref_mode := str(params.get("ref", "hand_first_excluding_played")).strip_edges().to_lower()
	if ref_mode != "hand_first_excluding_played":
		_append_log("变牌失败：未知 copy_rank 参照 '%s'" % ref_mode, "SYSTEM")
		return -1
	var hand := _hand_cards(context)
	if hand.is_empty():
		return -1
	var first = hand[0]
	if first is CardData:
		return int(first.rank)
	return -1


func _pile(context: Dictionary, field: String) -> Array:
	var dm = _get_deck_manager(context)
	if dm == null:
		return []
	var p = dm.get(field)
	return p.duplicate() if p is Array else []


## 取得本次变牌涉及的敌方控制器
func _enemy_controllers(context: Dictionary, source: String) -> Array:
	var out: Array = []
	if source == "enemy":
		var t = context.get("enemy_target")
		if t == null:
			var targets = context.get("targets", [])
			if targets is Array and not targets.is_empty():
				t = targets[0]
		var ctrl = _enemy_controller_of(t)
		if ctrl != null:
			out.append(ctrl)
		return out

	# all_enemies：优先用 enemy_targets，否则用 BattleQuery 的控制器
	var ets = context.get("enemy_targets", [])
	if ets is Array and not ets.is_empty():
		for e in ets:
			var ctrl = _enemy_controller_of(e)
			if ctrl != null and not out.has(ctrl):
				out.append(ctrl)
		return out
	return BattleQuery.enemy_nodes(context)


func _enemy_controller_of(node):
	if node == null or not (node is Node):
		return null
	var n := node as Node
	if n.has_method("get_planned_hand"):
		return n
	var ctrl = n.get_node_or_null("EnemyController")
	if ctrl == null and n.get_parent() != null:
		ctrl = n.get_parent().get_node_or_null("EnemyController")
	return ctrl


# =========================================================
# 选择
# =========================================================

func _choose_cards(candidates: Array, count: int, source: String) -> Array:
	var n := mini(count, candidates.size())
	if n <= 0:
		return []

	var options := _build_options(candidates)
	var ui_mode := "hand_select" if source == "hand" else "overlay"
	var request := {
		"title": "选择要变化的牌",
		"prompt": ("选择 %d 张手牌" % n) if source == "hand" else ("选择 %d 张" % n),
		"mode": "multi" if n > 1 else "single",
		"min": n,
		"max": n,
		"cancelable": false,
		"ui": ui_mode,
		"options": options,
	}
	var result: Dictionary = await ChoiceService.request_choice(request)
	var picked: Array = result.get("payloads", [])
	var filtered: Array = []
	for c in picked:
		if c is CardData and not c.is_joker():
			filtered.append(c)
	return filtered.slice(0, n)


func _build_options(candidates: Array) -> Array:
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
	return options


func _choose_suit() -> int:
	var options := [
		{"id": "SPADE", "label": "♠ 黑桃", "enabled": true},
		{"id": "HEART", "label": "♥ 红桃", "enabled": true},
		{"id": "CLUB", "label": "♣ 梅花", "enabled": true},
		{"id": "DIAMOND", "label": "♦ 方块", "enabled": true},
	]
	var request := {
		"title": "选择花色",
		"prompt": "变牌后的花色",
		"mode": "single",
		"min": 1,
		"max": 1,
		"cancelable": false,
		"ui": "overlay",
		"options": options,
	}
	var result: Dictionary = await ChoiceService.request_choice(request)
	var ids: Array = result.get("ids", [])
	if ids.is_empty():
		return -1
	return _parse_suit(str(ids[0]))


func _parse_suit(text: String) -> int:
	var key := text.strip_edges().to_upper()
	if CardData.Suit.has(key):
		return int(CardData.Suit[key])
	return -1


# =========================================================
# 构造变化
# =========================================================

func _make_transform(mode: String, duration: int, suit_value: int, copy_rank: int, source_label: String):
	match mode:
		"set_rank":
			var rank := int(params.get("rank", 1))
			return CardTransformScript.make_set_rank(rank, duration, source_label)
		"copy_rank":
			if copy_rank <= 0:
				return null
			return CardTransformScript.make_set_rank(copy_rank, duration, source_label)
		"set_suit":
			if suit_value < 0:
				return null
			return CardTransformScript.make_set_suit(suit_value, duration, source_label)
		"rank_delta":
			var delta := int(params.get("delta", 0))
			return CardTransformScript.make_rank_delta(delta, duration, source_label)
		"become":
			var cid := str(params.get("card_id", "")).strip_edges()
			if cid.is_empty():
				_append_log("变牌失败：become 缺少 card_id", "SYSTEM")
				return null
			var t = CardTransformScript.make_become(cid, duration, source_label)
			if t.target_card == null:
				_append_log("变牌失败：找不到目标卡 '%s'" % cid, "SYSTEM")
				return null
			return t
		_:
			_append_log("变牌失败：未知 mode '%s'" % mode, "SYSTEM")
			return null
