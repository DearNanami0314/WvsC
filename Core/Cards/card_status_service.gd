class_name CardStatusService
extends RefCounted

# =========================================================
# 卡牌状态服务 (Demo 1.8-P2)
# 职责：
#   - 施加 / 移除 / 按持续时间过期 CardInstance.statuses
#   - 打出时触发 ON_PLAY
#   - 手牌持有时重算 WHILE_HELD（只支持 hand）
#   - 存档序列化
# 说明：刻意不直接引用 CardInstance 类型，避免脚本循环依赖；
#       通过 card.statuses / card 的方法做 duck typing。
# =========================================================

const CardTransformScript := preload("res://Core/Cards/card_transform.gd")
const CardStatusInstanceScript := preload("res://Core/Cards/card_status_instance.gd")
const EFFECT_STACK_SCRIPT := preload("res://Core/Resolver/effect_stack.gd")

const CARD_STATUS_SOURCE_PREFIX := "cardstatus:"


# =========================================================
# 基础查询
# =========================================================

static func _is_card(card) -> bool:
	return card != null and card.get("statuses") != null


static func has(card, status_id: String) -> bool:
	if not _is_card(card) or status_id.is_empty():
		return false
	for st in card.statuses:
		if st != null and st.data != null and st.data.id == status_id:
			return true
	return false


static func get_status(card, status_id: String):
	if not _is_card(card):
		return null
	for st in card.statuses:
		if st != null and st.data != null and st.data.id == status_id:
			return st
	return null


static func is_play_blocked(card) -> bool:
	if not _is_card(card):
		return false
	for st in card.statuses:
		if st != null and st.data != null and st.data.play_blocked:
			return true
	return false


static func requires_extra_discard_on_play(card) -> bool:
	if not _is_card(card):
		return false
	for st in card.statuses:
		if st != null and st.data != null and st.data.extra_discard_on_play:
			return true
	return false


# =========================================================
# 施加 / 移除 / 过期
# =========================================================

static func apply(card, data: CardStatusData, duration: int = -1, stacks: int = 1, source: String = "") -> bool:
	if not _is_card(card) or data == null:
		return false
	if duration < 0:
		duration = CardTransformScript.duration_from_string(data.duration_default)

	var inst = CardStatusInstanceScript.new()
	inst.data = data
	inst.duration = duration
	inst.stacks = clampi(stacks, 1, maxi(data.max_stacks, 1))
	inst.source = source

	card.apply_card_status(inst)
	return true


static func remove(card, status_id: String) -> bool:
	if not _is_card(card) or status_id.is_empty():
		return false
	for i in range(card.statuses.size() - 1, -1, -1):
		var st = card.statuses[i]
		if st != null and st.data != null and st.data.id == status_id:
			card.statuses.remove_at(i)
			Events.card_status_changed.emit(card, null)
			return true
	return false


static func expire_card(card, duration: int) -> bool:
	if not _is_card(card):
		return false
	var kept: Array = []
	var changed := false
	for st in card.statuses:
		if st != null and st.duration == duration:
			changed = true
		else:
			kept.append(st)
	if not changed:
		return false
	card.statuses.clear()
	card.statuses.append_array(kept)
	Events.card_status_changed.emit(card, null)
	return true


static func expire_cards(cards: Array, duration: int) -> int:
	var n := 0
	for card in cards:
		if expire_card(card, duration):
			n += 1
	return n


# =========================================================
# 存档
# =========================================================

static func serialize_statuses(card) -> Array:
	if not _is_card(card):
		return []
	var out: Array = []
	for st in card.statuses:
		if st != null:
			out.append(st.to_dict())
	return out


static func deserialize_statuses(card, raw: Array) -> void:
	if not _is_card(card):
		return
	card.statuses.clear()
	for item in raw:
		var inst = CardStatusInstanceScript.from_dict(item)
		if inst != null:
			card.statuses.append(inst)


# =========================================================
# 打出时触发 ON_PLAY（默认在牌型技能之前）
# =========================================================

static func trigger_on_play(cards: Array, context: Dictionary) -> void:
	var stack = context.get("effect_stack")
	if stack == null:
		return

	var base := _base_context(context)
	for card in cards:
		if not _is_card(card):
			continue
		for st in card.statuses:
			if st == null or st.data == null:
				continue
			for trigger in st.data.triggers:
				if trigger == null or trigger.event != CardStatusTrigger.Event.Play:
					continue
				if trigger.timing == CardStatusTrigger.Timing.After:
					continue  # P2 只实现 before
				var ctx := _with_status(base, card, st, "play")
				if not _condition_ok(trigger.condition, ctx):
					continue
				_push_effects(trigger.effects, ctx)

	if not stack.is_empty():
		await stack.resolve_all()


# =========================================================
# 持有时重算（只支持手牌）
# =========================================================

static func refresh_while_held_hand(player_controller: Node) -> void:
	if player_controller == null:
		return
	var sc = player_controller.get_node_or_null("StatusComponent")
	var hm = player_controller.get("hand_manager")
	if sc == null or hm == null or not hm.has_method("get_cards"):
		return

	# 先移除上一轮由卡牌状态提供的玩家状态
	sc.remove_by_source_prefix(CARD_STATUS_SOURCE_PREFIX + "hand:")

	var temp_stack = EFFECT_STACK_SCRIPT.new()
	var base := _base_context({
		"player_controller": player_controller,
		"deck_manager": player_controller.get("deck_manager"),
		"hand_manager": hm,
		"effect_stack": temp_stack,
		"character_stats": player_controller.get("character_stats"),
	})

	for card in hm.get_cards():
		if not _is_card(card):
			continue
		for st in card.statuses:
			if st == null or st.data == null:
				continue
			if st.data.while_held_scope != CardStatusData.WhileHeldScope.Hand \
					and st.data.while_held_scope != CardStatusData.WhileHeldScope.Both:
				continue
			for trigger in st.data.triggers:
				if trigger == null or trigger.event != CardStatusTrigger.Event.Held:
					continue
				var ctx := _with_status(base, card, st, "hand")
				if not _condition_ok(trigger.condition, ctx):
					continue
				_push_effects(trigger.effects, ctx)

	if not temp_stack.is_empty():
		await temp_stack.resolve_all()


# =========================================================
# 内部
# =========================================================

static func _base_context(src: Dictionary) -> Dictionary:
	var player = src.get("player_controller")
	var hm = src.get("hand_manager")
	if hm == null and player != null:
		hm = player.get("hand_manager")
	var dm = src.get("deck_manager")
	if dm == null and player != null:
		dm = player.get("deck_manager")
	return {
		"source": "card_status",
		"source_node": player,
		"targets": [player] if player != null else [],
		"player_controller": player,
		"deck_manager": dm,
		"hand_manager": hm,
		"effect_stack": src.get("effect_stack"),
		"character_stats": src.get("character_stats"),
		"vars": {},
	}


static func _with_status(base: Dictionary, card, st, channel: String = "hand") -> Dictionary:
	var ctx := base.duplicate()
	ctx["card"] = card
	ctx["status_stacks"] = st.stacks if st != null else 1
	ctx["status_source_id"] = "%s%s:%s" % [
		CARD_STATUS_SOURCE_PREFIX,
		channel,
		("%s:%s" % [str(card.instance_id), str(st.data.id)]) if st != null and st.data != null else "unknown",
	]
	ctx["vars"] = {}
	return ctx


static func _condition_ok(condition: String, ctx: Dictionary) -> bool:
	var text := condition.strip_edges()
	if text.is_empty():
		return true
	var r := ConditionEvaluator.evaluate(text, ctx)
	if not bool(r.get("ok", false)):
		Log.d("[CardStatusService] 条件求值失败: %s (%s)" % [text, str(r.get("error", ""))])
		return false
	return bool(r.get("value", false))


static func _push_effects(configs: Array, ctx: Dictionary) -> void:
	var stack = ctx.get("effect_stack")
	if stack == null:
		return
	var effects: Array = []
	for config in configs:
		if config == null or str(config.effect_script_path).is_empty():
			continue
		var script = load(config.effect_script_path)
		if script == null:
			continue
		for _rep in range(maxi(int(ctx.get("status_stacks", 1)), 1)):
			var e = script.new()
			e.setup(config.params)
			effects.append(e)
	for i in range(effects.size() - 1, -1, -1):
		stack.push(effects[i], ctx)
