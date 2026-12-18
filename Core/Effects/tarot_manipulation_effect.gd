class_name TarotManipulationEffect
extends BaseEffect

# =========================================================
# 塔罗牌堆操控效果 (Demo 1.1)
# 职责：将 5 种塔罗牌堆操控封装为 BaseEffect, 在 EffectStack 中执行
#   - 继承 BaseEffect, 通过 params.manipulation_type 分支
#   - 含 await ChoiceService 的分支 (choose_one_of_three) 让 execute 隐式成协程
#   - 依赖 D6 EffectStack.resolve_all 升级为协程的 await support
#
# 5 种操控类型:
#   - "insert_card":        额外加入一张牌
#   - "delay_card":         当前牌延后 N 张
#   - "remove_by_tag":      剔除后续牌堆中某标签所有牌
#   - "fetch_by_tag":       在后续牌堆中找出某标签的牌并置顶
#   - "choose_one_of_three":从后续三张牌中选一张立即执行, 其余丢弃
#   - "skip_cards":         跳过后续 N 张牌（is_stage_end 不可跳过）
#   - "copy_cards":         复制指定 card_id 的牌插入当前牌之后
#   - "reshuffle_revealed": 从已翻牌中选 N 张非剧情牌放回待抽牌堆
#
# params 结构:
#   {"manipulation_type": <上述 5 个之一>, ... 具体参数见 _do_xxx 方法}
#
# context 字典要求含:
#   - "tarot_state": TarotState (必须)
#   - "run_config":  RunConfig  (用于查 stage.hidden_cards / special_tarot_pool)
#   - "source_card_id": String (触发此操控的塔罗牌, 日志用)
#
# 设计文档 §4.1.4 / §7
# =========================================================


# =========================================================
# 公开接口
# =========================================================

## 执行操控效果
## 注: execute 内含 await 分支, 隐式成为协程; 调用方需 await
func execute(context: Dictionary) -> void:
	var tarot_state: TarotState = context.get("tarot_state")
	var run_config: RunConfig = context.get("run_config")
	if tarot_state == null:
		push_warning("[TarotManipulationEffect] execute: context 缺 tarot_state")
		return
	var manipulation: String = params.get("manipulation_type", "")
	match manipulation:
		"insert_card":
			await _do_insert_card(tarot_state, run_config)
		"delay_card":
			_do_delay_card(tarot_state)
		"remove_by_tag":
			_do_remove_by_tag(tarot_state, run_config)
		"fetch_by_tag":
			_do_fetch_by_tag(tarot_state, run_config)
		"choose_one_of_three":
			await _do_choose_three(tarot_state, run_config, context)
		"skip_cards":
			_do_skip_cards(tarot_state, run_config)
		"copy_cards":
			_do_copy_cards(tarot_state, run_config)
		"reshuffle_revealed":
			_do_reshuffle_revealed(tarot_state, run_config)
		_:
			push_warning("[TarotManipulationEffect] 未知 manipulation_type: %s" % manipulation)


## 按 id/句柄解析 TarotCard（句柄 → card_id 再查表）
func _resolve(card_id: String, stage: TarotDeck, run_config: RunConfig) -> TarotCard:
	var cid := TarotState.card_id_of(card_id)
	if stage != null:
		var c := stage.get_card_by_id(cid)
		if c != null:
			return c
	if run_config != null:
		return run_config.find_tarot_card_anywhere(cid)
	return null


# =========================================================
# 内部实现：5 种操控分支
# =========================================================

# -------------------------
# 7.1 insert_card - 额外加入一张牌
# -------------------------
# params: {
#   "card_id_to_insert": String,  # 优先 current_stage.hidden_cards 查; 未找到则查 special_tarot_pool (移除式)
#   "position": "top"|"bottom"|"random",
# }
func _do_insert_card(tarot_state: TarotState, run_config: RunConfig) -> void:
	var card_id: String = params.get("card_id_to_insert", "")
	var pos: String = params.get("position", "top")
	if card_id.is_empty():
		push_warning("[insert_card] card_id_to_insert 为空")
		return
	var card: TarotCard = null
	# 1. 优先本关 hidden_cards
	if run_config != null and tarot_state.current_stage_index >= 0 \
			and tarot_state.current_stage_index < run_config.stages.size():
		var stage: TarotDeck = run_config.stages[tarot_state.current_stage_index]
		if stage != null:
			card = stage.get_hidden_card_by_id(card_id)
			if card != null:
				stage.remove_hidden_card(card_id)
	# 2. 走周目级 special pool（不消耗，可重复使用）
	if card == null:
		card = tarot_state.find_special_card(card_id)
	if card == null:
		push_warning("[insert_card] 未找到 card_id: %s (hidden_cards 与 special_pool 均无)" % card_id)
		return
	# 插入 deck_pending（用唯一句柄，避免与同名牌冲突）
	var handle: String = tarot_state.make_handle(card_id)
	match pos:
		"top":
			# 顶在数组末尾, push_back 让它下次翻
			tarot_state.deck_pending.push_back(handle)
		"bottom":
			# 底在数组开头, push_front 让它最后翻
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
			push_warning("[insert_card] 未知 position: %s, 默认 top" % pos)
			tarot_state.deck_pending.push_back(handle)
	Events.tarot_manipulation_applied.emit("insert_card", card_id)
	Log.s("塔罗操控: 插入牌 %s 于 %s" % [card_id, pos], "TAROT")


# -------------------------
# 7.2 delay_card - 当前牌延后 N 张
# -------------------------
# params: {
#   "delay_by": int,    # 重新插入 deck_pending 倒数 N 位置
# }
# 约束: 同一 TarotCard.on_reveal_manipulations 中 delay_card 至多 1 次 (ConfiguredEffect 验证阶段检查)
func _do_delay_card(tarot_state: TarotState) -> void:
	var delay_by: int = int(params.get("delay_by", 1))
	if tarot_state.deck_consuming.is_empty():
		push_warning("[delay_card] deck_consuming 空, 无当前牌可延后")
		return
	var card_id: String = tarot_state.deck_consuming.pop_back()
	# 插入 deck_pending 倒数 delay_by 位置
	# 若 deck_pending=[e, m1, m0, s] (顶=s 末尾), 想插到倒数 delay_by=3
	# 即插入位置 size - delay_by = 4 - 3 = 1, 即数组第二位 [e, card, m1, m0, s]
	# 然后翻牌顺序变成: s → m0 → m1 → card → e  (延后到倒数第二位翻)
	var insert_pos: int = maxi(0, tarot_state.deck_pending.size() - delay_by)
	tarot_state.deck_pending.insert(insert_pos, card_id)
	tarot_state.current_card_id = ""
	Events.tarot_manipulation_applied.emit("delay_card", card_id)
	Log.s("塔罗操控: 延后牌 %s %d 张" % [card_id, delay_by], "TAROT")


# -------------------------
# 7.3 remove_by_tag - 剔除标签所有牌
# -------------------------
# params: {
#   "tag": String,
#   "scope": "remaining",   # "remaining" = 仅 deck_pending (本设计仅支持 remaining)
# }
func _do_remove_by_tag(tarot_state: TarotState, run_config: RunConfig) -> void:
	var tag: String = params.get("tag", "")
	var scope: String = params.get("scope", "remaining")
	if tag.is_empty():
		push_warning("[remove_by_tag] tag 为空")
		return
	if scope != "remaining":
		push_warning("[remove_by_tag] 仅支持 scope=remaining, 实际=%s" % scope)
	# 在 deck_pending 中筛选含此 tag 的牌
	var stage: TarotDeck = null
	if run_config != null and tarot_state.current_stage_index >= 0 \
			and tarot_state.current_stage_index < run_config.stages.size():
		stage = run_config.stages[tarot_state.current_stage_index]
	var removed: Array[String] = []
	var i: int = tarot_state.deck_pending.size() - 1
	while i >= 0:
		var card_id: String = tarot_state.deck_pending[i]
		var card: TarotCard = _resolve(card_id, stage, run_config)
		if card != null and card.has_tag(tag):
			tarot_state.discarded_in_stage.append(card_id)
			tarot_state.deck_pending.remove_at(i)
			removed.append(card_id)
		i -= 1
	for card_id in removed:
		Events.tarot_manipulation_applied.emit("remove_by_tag", card_id)
	Log.s("塔罗操控: 按 tag=%s 剔除 %d 张" % [tag, removed.size()], "TAROT")


# -------------------------
# 7.4 fetch_by_tag - 找某标签卡置顶
# -------------------------
# params: {
#   "tag": String,
#   "count": int = 1,
# }
func _do_fetch_by_tag(tarot_state: TarotState, run_config: RunConfig) -> void:
	var tag: String = params.get("tag", "")
	var count: int = int(params.get("count", 1))
	if tag.is_empty():
		push_warning("[fetch_by_tag] tag 为空")
		return
	var stage: TarotDeck = null
	if run_config != null and tarot_state.current_stage_index >= 0 \
			and tarot_state.current_stage_index < run_config.stages.size():
		stage = run_config.stages[tarot_state.current_stage_index]
	# 在 deck_pending 中找 count 个含此 tag 的牌, 移到顶 (数组末尾)
	var found: Array[String] = []
	var i: int = 0
	while i < tarot_state.deck_pending.size() and found.size() < count:
		var card_id: String = tarot_state.deck_pending[i]
		var card: TarotCard = _resolve(card_id, stage, run_config)
		if card != null and card.has_tag(tag):
			found.append(card_id)
			tarot_state.deck_pending.remove_at(i)
		else:
			i += 1
	if found.is_empty():
		push_warning("[fetch_by_tag] 未在 deck_pending 中找到 tag=%s 的牌" % tag)
		return
	# 全部置顶即 push_back (顶在数组末尾)
	for card_id in found:
		tarot_state.deck_pending.push_back(card_id)
	for card_id in found:
		Events.tarot_manipulation_applied.emit("fetch_by_tag", card_id)
	Log.s("塔罗操控: fetch tag=%s 置顶 %d 张" % [tag, found.size()], "TAROT")


# -------------------------
# 7.5 choose_one_of_three - 三选一立即执行
# -------------------------
# params: {}  # 无额外参数
# 实现: 从 deck_pending 顶取 3 张, 用 ChoiceService 展示, 玩家选 1 留顶, 其余丢弃
# 注: 异步 await ChoiceService.request_choice 需 D6 EffectStack 协程支持
func _do_choose_three(tarot_state: TarotState, run_config: RunConfig, _context: Dictionary) -> void:
	# 从 deck_pending 顶取 3 张 (顶在数组末尾, pop_back 弹顶)
	var candidates: Array[String] = []
	for _i in range(mini(3, tarot_state.deck_pending.size())):
		candidates.append(tarot_state.deck_pending.pop_back())
	if candidates.is_empty():
		push_warning("[choose_one_of_three] deck_pending 空, 无牌可选")
		return
	# 构建 ChoiceService options
	var stage: TarotDeck = null
	if run_config != null and tarot_state.current_stage_index >= 0 \
			and tarot_state.current_stage_index < run_config.stages.size():
		stage = run_config.stages[tarot_state.current_stage_index]
	var options: Array = []
	for card_id in candidates:
		var card: TarotCard = _resolve(card_id, stage, run_config)
		if card != null:
			options.append({
				"id": card_id,
				"label": card.display_name,
				"desc": card.description,
				"enabled": true,
				"payload": card_id,
			})
		else:
			options.append({
				"id": card_id,
				"label": card_id,
				"desc": "",
				"enabled": true,
				"payload": card_id,
			})
	var request := {
		"title": "命运抉择",
		"prompt": "选择一张塔罗牌, 其余丢弃",
		"mode": "single",
		"min": 1,
		"max": 1,
		"cancelable": false,
		"options": options,
	}
	var result: Dictionary = await ChoiceService.request_choice(request)
	if result.get("cancelled", false):
		# 全部丢弃
		for card_id in candidates:
			tarot_state.discarded_in_stage.append(card_id)
		Log.s("塔罗操控: 三选一 已取消, 全部 %d 张丢弃" % candidates.size(), "TAROT")
		return
	var chosen_id: String = ""
	var payloads: Array = result.get("payloads", [])
	if not payloads.is_empty():
		chosen_id = str(payloads[0])
	# 选中的留在 deck_pending 顶 (push_back, 下次翻牌时进入)
	var discarded_count := 0
	if not chosen_id.is_empty():
		tarot_state.deck_pending.push_back(chosen_id)
	for card_id in candidates:
		if card_id != chosen_id:
			tarot_state.discarded_in_stage.append(card_id)
			discarded_count += 1
	Events.tarot_manipulation_applied.emit("choose_one_of_three", chosen_id)
	Log.s("塔罗操控: 三选一 选定 %s, 其余 %d 张丢弃" % [chosen_id, discarded_count], "TAROT")


# -------------------------
# skip_cards - 跳过后续 N 张牌（战车）
# -------------------------
# params: {
#   "count": int,  # 跳过数量
# }
# 规则: is_stage_end 的牌不可跳过，遇到则停止跳过
func _do_skip_cards(tarot_state: TarotState, run_config: RunConfig) -> void:
	var count: int = int(params.get("count", 3))
	var stage: TarotDeck = null
	if run_config != null and tarot_state.current_stage_index >= 0 \
			and tarot_state.current_stage_index < run_config.stages.size():
		stage = run_config.stages[tarot_state.current_stage_index]
	var skipped: Array[String] = []
	for _i in range(count):
		if tarot_state.deck_pending.is_empty():
			break
		var card_id: String = tarot_state.deck_pending.pop_back()
		# 检查是否 is_stage_end
		var card: TarotCard = _resolve(card_id, stage, run_config)
		if card != null and card.is_stage_end:
			# 不可跳过，放回顶
			tarot_state.deck_pending.push_back(card_id)
			Log.d("[skip_cards] 遇到 is_stage_end (%s), 停止跳过" % card_id)
			break
		tarot_state.discarded_in_stage.append(card_id)
		skipped.append(card_id)
	for card_id in skipped:
		Events.tarot_manipulation_applied.emit("skip_cards", card_id)
	Log.s("塔罗操控: 跳过 %d 张牌" % skipped.size(), "TAROT")


# -------------------------
# copy_cards - 复制指定牌插入当前牌之后（倒吊人）
# -------------------------
# params: {
#   "card_ids_to_copy": Array[String],  # 要复制的 card_id 列表
#   "position": "top"|"bottom",         # 插入位置（默认 top = 当前牌之后）
# }
# 复制 = 将同一 card_id 再次插入 deck_pending
# reveal_next 时 deck.get_card_by_id 会返回同一 TarotCard 实例（走同样节点链）
func _do_copy_cards(tarot_state: TarotState, run_config: RunConfig) -> void:
	var card_ids: Array = params.get("card_ids_to_copy", [])
	var pos: String = params.get("position", "top")
	if card_ids.is_empty():
		push_warning("[copy_cards] card_ids_to_copy 为空")
		return
	# 验证 card_id 在当前 stage 中存在
	var stage: TarotDeck = null
	if run_config != null and tarot_state.current_stage_index >= 0 \
			and tarot_state.current_stage_index < run_config.stages.size():
		stage = run_config.stages[tarot_state.current_stage_index]
	for cid in card_ids:
		var card_id: String = str(cid)
		var card: TarotCard = _resolve(card_id, stage, run_config)
		if card == null:
			push_warning("[copy_cards] 未找到 card_id: %s, 跳过" % card_id)
			continue
		var handle: String = tarot_state.make_handle(card_id)
		match pos:
			"top":
				tarot_state.deck_pending.push_back(handle)
			"bottom":
				tarot_state.deck_pending.push_front(handle)
			_:
				tarot_state.deck_pending.push_back(handle)
		Events.tarot_manipulation_applied.emit("copy_cards", card_id)
	Log.s("塔罗操控: 复制 %d 张牌插入 %s" % [card_ids.size(), pos], "TAROT")


# -------------------------
# reshuffle_revealed - 从已翻牌中选 N 张非剧情牌放回待抽牌堆（审判）
# -------------------------
# params: {
#   "count": int,  # 放回数量
# }
# 规则: 仅选 is_story=false 的牌; 从 deck_revealed 移除, 随机插入 deck_pending
func _do_reshuffle_revealed(tarot_state: TarotState, run_config: RunConfig) -> void:
	var count: int = int(params.get("count", 3))
	var stage: TarotDeck = null
	if run_config != null and tarot_state.current_stage_index >= 0 \
			and tarot_state.current_stage_index < run_config.stages.size():
		stage = run_config.stages[tarot_state.current_stage_index]
	# 筛选 deck_revealed 中 is_story=false 的牌
	var eligible: Array[String] = []
	for card_id in tarot_state.deck_revealed:
		var card: TarotCard = _resolve(card_id, stage, run_config)
		if card != null and not card.is_story:
			eligible.append(card_id)
	if eligible.is_empty():
		Log.d("[reshuffle_revealed] 无可重洗的非剧情牌")
		return
	# 随机选 count 张
	RunManager.shuffle_array(eligible)
	var to_reshuffle: Array[String] = []
	for i in range(mini(count, eligible.size())):
		to_reshuffle.append(eligible[i])
	# 从 deck_revealed 移除
	for card_id in to_reshuffle:
		tarot_state.deck_revealed.erase(card_id)
		# 随机插入 deck_pending
		if tarot_state.deck_pending.is_empty():
			tarot_state.deck_pending.push_back(card_id)
		else:
			var idx: int = RunManager.rand_int(tarot_state.deck_pending.size() + 1)
			if tarot_state.stage_rng != null:
				idx = tarot_state.stage_rng.randi_range(0, tarot_state.deck_pending.size())
			tarot_state.deck_pending.insert(idx, card_id)
		Events.tarot_manipulation_applied.emit("reshuffle_revealed", card_id)
	Log.s("塔罗操控: 重洗 %d 张非剧情牌回待抽牌堆" % to_reshuffle.size(), "TAROT")