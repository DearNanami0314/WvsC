class_name TarotEffectExecutor
extends RefCounted

# =========================================================
# 塔罗效果原语执行器 (Demo 1.4)
# 职责：把"效果牌"（card_type=EFFECT）的配置翻译成对 TarotState/CharacterStats 的操作
#   - 只操作数据，不直接接触场景树
#   - 每个 effect_type 对应一个基础原语；具体效果由 TarotEffectConfig 组合原语实现
#   - 需要二次 UI 的原语（wheel_of_fortune）不在此处弹 UI，只返回 needs_ui 标记，
#     由状态机切入 EffectSelectingState 完成交互后调用 apply_* 收尾
#
# context 字典要求含：
#   - "tarot_state": TarotState (必须)
#   - "run_config":  RunConfig  (查 stage.hidden_cards / special_tarot_pool)
#   - "character_stats": CharacterStats (heal/gold/flag 原语用, 可空)
#   - "source_card_id": String (日志用)
#
# 详见：开发文档/塔罗抽牌视图-设计方案.md §5
# =========================================================

# -------------------------
# 原语名常量
# -------------------------
const P_INSERT := "insert_card"
const P_REMOVE := "remove_cards"
const P_DELAY := "delay_cards"
const P_SKIP := "skip_cards"
const P_HEAL := "heal"
const P_WHEEL := "wheel_of_fortune"
const P_RANDOM_ENCOUNTER := "random_encounter"
const P_GAIN_GOLD := "gain_gold"
const P_LOSE_GOLD := "lose_gold"
const P_ADD_FLAG := "add_flag"
const P_COPY := "copy_cards"
const P_RESHUFFLE := "reshuffle_revealed"


# =========================================================
# 公开入口
# =========================================================

## 执行一个效果配置
## 返回结果字典：
##   { "ok": bool, "needs_ui": String, "ui_data": Dictionary, "message": String }
## needs_ui 非空表示需要状态机二次交互（目前仅 "wheel_of_fortune"）
## 注：本函数不含 await，保持同步；需要 UI 的原语返回标记后由状态机处理
func execute(effect: TarotEffectConfig, context: Dictionary) -> Dictionary:
	if effect == null or not effect.is_valid():
		return _fail("效果配置为空或无效")
	var tarot_state: TarotState = context.get("tarot_state")
	if tarot_state == null:
		return _fail("context 缺 tarot_state")
	var run_config: RunConfig = context.get("run_config")
	var character_stats: CharacterStats = context.get("character_stats")
	var source: String = str(context.get("source_card_id", ""))

	match effect.effect_type:
		P_INSERT:
			return _do_insert_card(effect, tarot_state, run_config)
		P_REMOVE:
			return _do_remove_cards(effect, tarot_state, run_config)
		P_DELAY:
			return _do_delay_cards(effect, tarot_state)
		P_SKIP:
			return _do_skip_cards(effect, tarot_state, run_config)
		P_HEAL:
			return _do_heal(effect, character_stats)
		P_WHEEL:
			return _do_wheel_prepare(tarot_state)
		P_RANDOM_ENCOUNTER:
			return _do_random_encounter(effect, tarot_state, run_config)
		P_GAIN_GOLD:
			return _do_gain_gold(effect, character_stats)
		P_LOSE_GOLD:
			return _do_lose_gold(effect, character_stats)
		P_ADD_FLAG:
			return _do_add_flag(effect, character_stats)
		P_COPY:
			return _do_copy_cards(effect, tarot_state, run_config)
		P_RESHUFFLE:
			return _do_reshuffle_revealed(effect, tarot_state, run_config)
		_:
			push_warning("[TarotEffectExecutor] 未知原语: %s (source=%s)" % [effect.effect_type, source])
			return _fail("未知原语: %s" % effect.effect_type)


## 收尾 wheel_of_fortune：选中的牌回到待抽牌堆顶，其余丢弃
func apply_wheel_choice(tarot_state: TarotState, candidates: Array, chosen_id: String) -> void:
	if tarot_state == null:
		return
	for card_id in candidates:
		var id := str(card_id)
		if id == chosen_id:
			tarot_state.deck_pending.push_back(id)
		else:
			tarot_state.discarded_in_stage.append(id)
	Events.tarot_manipulation_applied.emit("wheel_of_fortune", chosen_id)
	Log.s("塔罗效果: 命运之轮选定 %s, 其余 %d 张丢弃" % [chosen_id, maxi(0, candidates.size() - 1)], "TAROT")


# =========================================================
# 原语实现
# =========================================================

## insert_card: {card_id, position: top|bottom|random}
func _do_insert_card(effect: TarotEffectConfig, tarot_state: TarotState, run_config: RunConfig) -> Dictionary:
	var card_id: String = str(effect.get_param("card_id", effect.get_param("card_id_to_insert", "")))
	var pos: String = str(effect.get_param("position", "top"))
	if card_id.is_empty():
		return _fail("insert_card: card_id 为空")
	var card: TarotCard = _find_insertable_card(card_id, tarot_state, run_config)
	if card == null:
		return _fail("insert_card: 未找到 %s (hidden_cards / special_pool 均无)" % card_id)
	var handle: String = tarot_state.make_handle(card_id)
	match pos:
		"top":
			tarot_state.deck_pending.push_back(handle)
		"bottom":
			tarot_state.deck_pending.push_front(handle)
		"random":
			if tarot_state.deck_pending.is_empty():
				tarot_state.deck_pending.push_back(handle)
			else:
				var idx: int = RunManager.rand_int(tarot_state.deck_pending.size() + 1)
				if tarot_state.stage_rng != null:
					idx = tarot_state.stage_rng.randi_range(0, tarot_state.deck_pending.size())
				tarot_state.deck_pending.insert(idx, handle)
		_:
			tarot_state.deck_pending.push_back(handle)
	Events.tarot_manipulation_applied.emit("insert_card", card_id)
	Log.s("塔罗效果: 插入牌 %s 于 %s" % [card_id, pos], "TAROT")
	return _ok("插入 %s" % card_id)


## remove_cards: {tag?, card_id?, count?, scope: remaining}
func _do_remove_cards(effect: TarotEffectConfig, tarot_state: TarotState, run_config: RunConfig) -> Dictionary:
	var tag: String = str(effect.get_param("tag", ""))
	var target_id: String = str(effect.get_param("card_id", ""))
	var count: int = int(effect.get_param("count", -1))   # -1 = 不限
	if tag.is_empty() and target_id.is_empty():
		return _fail("remove_cards: 需指定 tag 或 card_id")
	var removed: Array[String] = []
	var i: int = tarot_state.deck_pending.size() - 1
	while i >= 0:
		if count >= 0 and removed.size() >= count:
			break
		var entry: String = tarot_state.deck_pending[i]
		var card_id: String = TarotState.card_id_of(entry)
		var card: TarotCard = _resolve_card(entry, tarot_state, run_config)
		if card == null:
			i -= 1
			continue
		# 保护首尾牌与重要剧情牌：不可删除
		if card.is_stage_start or card.is_stage_end or card.is_story:
			i -= 1
			continue
		var matched := false
		if not target_id.is_empty():
			matched = card_id == target_id
		elif not tag.is_empty():
			matched = card.has_tag(tag)
		if matched:
			tarot_state.discarded_in_stage.append(entry)
			tarot_state.deck_pending.remove_at(i)
			removed.append(entry)
		i -= 1
	for entry in removed:
		Events.tarot_manipulation_applied.emit("remove_cards", TarotState.card_id_of(entry))
	Log.s("塔罗效果: 删除 %d 张牌 (tag=%s id=%s)" % [removed.size(), tag, target_id], "TAROT")
	return _ok("删除 %d 张" % removed.size())


## delay_cards: {card_ids?: Array, count: int}
## 未指定 card_ids 时，默认延后当前选项
func _do_delay_cards(effect: TarotEffectConfig, tarot_state: TarotState) -> Dictionary:
	var count: int = int(effect.get_param("count", 1))
	var ids_variant: Variant = effect.get_param("card_ids", null)
	# 收集要延后的"句柄"：
	#   未指定 card_ids → 默认延后当前选项（已是句柄）
	#   指定 card_ids（配置里是裸 card_id）→ 在三个数组中找出匹配的句柄
	var handles: Array[String] = []
	if ids_variant is Array and not (ids_variant as Array).is_empty():
		var wanted: Array = ids_variant
		for arr in [tarot_state.current_choices, tarot_state.candidate_pool, tarot_state.deck_pending]:
			for h in arr:
				var hs := str(h)
				if (hs in wanted or TarotState.card_id_of(hs) in wanted) and not handles.has(hs):
					handles.append(hs)
	else:
		for h in tarot_state.current_choices:
			handles.append(str(h))
	if handles.is_empty():
		return _fail("delay_cards: 无牌可延后")
	for h in handles:
		tarot_state.current_choices.erase(h)
		tarot_state.candidate_pool.erase(h)
		tarot_state.deck_pending.erase(h)
		# 重新插入到倒数 count 位置
		var insert_pos: int = maxi(0, tarot_state.deck_pending.size() - count)
		tarot_state.deck_pending.insert(insert_pos, h)
	for h in handles:
		Events.tarot_manipulation_applied.emit("delay_cards", TarotState.card_id_of(h))
	Log.s("塔罗效果: 延后 %d 张牌 by %d" % [handles.size(), count], "TAROT")
	return _ok("延后 %d 张" % handles.size())


## skip_cards: {count}
## 从牌堆顶开始丢弃 count 张"非重要剧情牌"；重要剧情牌（stage_start/end/story）保留
func _do_skip_cards(effect: TarotEffectConfig, tarot_state: TarotState, run_config: RunConfig) -> Dictionary:
	var count: int = int(effect.get_param("count", 3))
	var skipped: Array[String] = []
	var keep: Array[String] = []   # 从顶到底收集保留牌
	var i: int = tarot_state.deck_pending.size() - 1
	while i >= 0:
		var card_id: String = tarot_state.deck_pending[i]
		var card: TarotCard = _resolve_card(card_id, tarot_state, run_config)
		var protected: bool = card != null and (card.is_stage_end or card.is_stage_start or card.is_story)
		if not protected and skipped.size() < count:
			# 丢弃这张非剧情牌
			tarot_state.discarded_in_stage.append(card_id)
			skipped.append(card_id)
		else:
			keep.append(card_id)
		i -= 1
	# keep 是"顶→底"顺序，反转回数组顺序（底→顶）
	keep.reverse()
	tarot_state.deck_pending.clear()
	for card_id in keep:
		tarot_state.deck_pending.append(card_id)
	for card_id in skipped:
		Events.tarot_manipulation_applied.emit("skip_cards", card_id)
	Log.s("塔罗效果: 跳过 %d 张非剧情牌" % skipped.size(), "TAROT")
	var res := _ok("跳过 %d 张" % skipped.size())
	res["skipped"] = skipped   # 供视图播放"抽三张丢弃"动画
	return res


## heal: {amount}  从弃牌堆底部移 N 张回就绪牌堆
func _do_heal(effect: TarotEffectConfig, character_stats: CharacterStats) -> Dictionary:
	var amount: int = int(effect.get_param("amount", 1))
	if character_stats == null:
		return _fail("heal: 无 character_stats")
	var moved := 0
	for _i in range(amount):
		if character_stats.discard_pile.is_empty():
			break
		var card = character_stats.discard_pile.pop_front()
		character_stats.draw_pile.append(card)
		moved += 1
	RunManager.shuffle_array(character_stats.draw_pile)
	Log.s("塔罗效果: 从弃牌堆恢复 %d 张牌到就绪牌堆" % moved, "TAROT")
	return _ok("恢复 %d 张" % moved)


## wheel_of_fortune: {} 预处理，弹出后续最多 3 张交状态机展示
func _do_wheel_prepare(tarot_state: TarotState) -> Dictionary:
	var candidates: Array[String] = []
	for _i in range(mini(3, tarot_state.deck_pending.size())):
		candidates.append(tarot_state.deck_pending.pop_back())
	if candidates.is_empty():
		return _fail("wheel_of_fortune: 后续无牌可选")
	return {
		"ok": true,
		"needs_ui": P_WHEEL,
		"ui_data": {"candidates": candidates},
		"message": "命运之轮",
	}


## random_encounter: {pool_tag, count}
func _do_random_encounter(effect: TarotEffectConfig, tarot_state: TarotState, run_config: RunConfig) -> Dictionary:
	var pool_tag: String = str(effect.get_param("pool_tag", ""))
	var count: int = int(effect.get_param("count", 1))
	var inserted: Array[String] = []
	for _i in range(count):
		var card: TarotCard = null
		if not pool_tag.is_empty():
			card = tarot_state.find_special_card_by_tag(pool_tag)
		if card == null:
			card = _take_random_hidden_card(tarot_state, run_config)
		if card == null:
			break
		tarot_state.deck_pending.push_back(tarot_state.make_handle(card.card_id))
		inserted.append(card.card_id)
		Events.tarot_manipulation_applied.emit("random_encounter", card.card_id)
	Log.s("塔罗效果: 随机遭遇插入 %d 张牌 (pool_tag=%s)" % [inserted.size(), pool_tag], "TAROT")
	if inserted.is_empty():
		return _fail("random_encounter: 无可插入的牌")
	return _ok("插入 %d 张" % inserted.size())


## gain_gold: {amount}
func _do_gain_gold(effect: TarotEffectConfig, character_stats: CharacterStats) -> Dictionary:
	var amount: int = int(effect.get_param("amount", 0))
	if character_stats == null:
		return _fail("gain_gold: 无 character_stats")
	character_stats.add_gold(amount)
	Events.gold_changed.emit(character_stats.gold)
	Log.s("塔罗效果: 获得 %d 金币" % amount, "TAROT")
	return _ok("获得 %d 金币" % amount)


## lose_gold: {amount}
func _do_lose_gold(effect: TarotEffectConfig, character_stats: CharacterStats) -> Dictionary:
	var amount: int = int(effect.get_param("amount", 0))
	if character_stats == null:
		return _fail("lose_gold: 无 character_stats")
	character_stats.spend_gold(amount)
	Events.gold_changed.emit(character_stats.gold)
	Log.s("塔罗效果: 失去 %d 金币" % amount, "TAROT")
	return _ok("失去 %d 金币" % amount)


## add_flag: {flag}
func _do_add_flag(effect: TarotEffectConfig, character_stats: CharacterStats) -> Dictionary:
	var flag: String = str(effect.get_param("flag", ""))
	if flag.is_empty():
		return _fail("add_flag: flag 为空")
	if character_stats == null:
		return _fail("add_flag: 无 character_stats")
	character_stats.add_flag(flag)
	Log.s("塔罗效果: 设置标记 %s" % flag, "TAROT")
	return _ok("标记 %s" % flag)


## copy_cards: {card_ids_to_copy: Array, position: top|bottom}
func _do_copy_cards(effect: TarotEffectConfig, tarot_state: TarotState, run_config: RunConfig) -> Dictionary:
	var ids: Array = effect.get_param("card_ids_to_copy", [])
	var pos: String = str(effect.get_param("position", "top"))
	if ids.is_empty():
		return _fail("copy_cards: card_ids_to_copy 为空")
	var copied: Array[String] = []
	for cid in ids:
		var card: TarotCard = _resolve_card(str(cid), tarot_state, run_config)
		if card == null:
			continue
		var handle: String = tarot_state.make_handle(str(cid))
		if pos == "bottom":
			tarot_state.deck_pending.push_front(handle)
		else:
			tarot_state.deck_pending.push_back(handle)
		copied.append(str(cid))
		Events.tarot_manipulation_applied.emit("copy_cards", str(cid))
	Log.s("塔罗效果: 复制 %d 张牌插入 %s" % [copied.size(), pos], "TAROT")
	if copied.is_empty():
		return _fail("copy_cards: 无可复制的牌")
	return _ok("复制 %d 张" % copied.size())


## reshuffle_revealed: {count}  从已走过的牌（path_slots）中把非剧情牌洗回牌堆
func _do_reshuffle_revealed(effect: TarotEffectConfig, tarot_state: TarotState, run_config: RunConfig) -> Dictionary:
	var count: int = int(effect.get_param("count", 3))
	# 新流程历史 = path_slots；排除最后一张（当前牌自身）
	var history: Array = tarot_state.path_slots.duplicate()
	if not history.is_empty():
		history.remove_at(history.size() - 1)
	for id in tarot_state.deck_revealed:
		if not history.has(id):
			history.append(id)
	var eligible: Array[String] = []
	for card_id in history:
		var card: TarotCard = _resolve_card(str(card_id), tarot_state, run_config)
		if card != null and not card.is_story and not card.is_stage_start and not card.is_stage_end:
			eligible.append(str(card_id))
	if eligible.is_empty():
		Log.d("[reshuffle_revealed] 无可重洗的非剧情牌")
		return _ok("重洗 0 张")
	RunManager.shuffle_array(eligible)
	var picked: Array[String] = []
	for i in range(mini(count, eligible.size())):
		picked.append(eligible[i])
	for card_id in picked:
		tarot_state.path_slots.erase(card_id)
		tarot_state.deck_revealed.erase(card_id)
		if tarot_state.deck_pending.is_empty():
			tarot_state.deck_pending.push_back(card_id)
		else:
			var idx: int = RunManager.rand_int(tarot_state.deck_pending.size() + 1)
			if tarot_state.stage_rng != null:
				idx = tarot_state.stage_rng.randi_range(0, tarot_state.deck_pending.size())
			tarot_state.deck_pending.insert(idx, card_id)
		Events.tarot_manipulation_applied.emit("reshuffle_revealed", card_id)
	Log.s("塔罗效果: 重洗 %d 张非剧情牌回牌堆" % picked.size(), "TAROT")
	return _ok("重洗 %d 张" % picked.size())


# =========================================================
# 内部辅助
# =========================================================
## 按 id 查牌（先本关，再周目范围）；入参可为"句柄"或裸 card_id
func _resolve_card(handle: String, tarot_state: TarotState, run_config: RunConfig) -> TarotCard:
	var card_id := TarotState.card_id_of(handle)
	var stage: TarotDeck = _get_current_stage(tarot_state, run_config)
	if stage != null:
		var c: TarotCard = stage.get_card_by_id(card_id)
		if c != null:
			return c
	if run_config != null:
		return run_config.find_tarot_card_anywhere(card_id)
	return null


func _get_current_stage(tarot_state: TarotState, run_config: RunConfig) -> TarotDeck:
	if run_config == null or tarot_state == null:
		return null
	var idx: int = tarot_state.current_stage_index
	if idx < 0 or idx >= run_config.stages.size():
		return null
	return run_config.stages[idx]


## 查可插入的牌：优先 hidden_cards（并移除），再 special_tarot_pool（不消耗，可重复使用）
func _find_insertable_card(card_id: String, tarot_state: TarotState, run_config: RunConfig) -> TarotCard:
	var stage: TarotDeck = _get_current_stage(tarot_state, run_config)
	if stage != null:
		var hidden: TarotCard = stage.get_hidden_card_by_id(card_id)
		if hidden != null:
			stage.remove_hidden_card(card_id)
			return hidden
	return tarot_state.find_special_card(card_id)


## 随机取一张本关 hidden_card
func _take_random_hidden_card(tarot_state: TarotState, run_config: RunConfig) -> TarotCard:
	var stage: TarotDeck = _get_current_stage(tarot_state, run_config)
	if stage == null or stage.hidden_cards.is_empty():
		return null
	var pick: TarotCard = stage.hidden_cards[RunManager.rand_int(stage.hidden_cards.size())]
	if pick != null:
		stage.remove_hidden_card(pick.card_id)
	return pick


func _ok(message: String) -> Dictionary:
	return {"ok": true, "needs_ui": "", "ui_data": {}, "message": message}


func _fail(message: String) -> Dictionary:
	return {"ok": false, "needs_ui": "", "ui_data": {}, "message": message}
