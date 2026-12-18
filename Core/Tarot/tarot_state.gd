class_name TarotState
extends RefCounted

# =========================================================
# 周目内塔罗运行时状态 (Demo 1.1)
# 职责：跟踪当前关的塔罗牌堆状态——位置/牌池/操控/存档
#   - 由 RunState 持有, 跨场景持久（RefCounted 不随场景销毁）
#   - start_stage(deck, run_seed, special_pool): 初始化下一关, 洗牌
#   - reveal_next(deck): 翻开下一张牌（玩家点击牌堆触发）
#   - consume_current(): 标记当前牌消化完（组末节点完成时）
#   - 5 种操控效果读写 deck_pending/discarded_in_stage
#
# 与 RunConfig 的关系：
#   RunConfig.stages: Array[TarotDeck]         = 静态关卡定义
#   RunConfig.special_tarot_pool: Array[TarotCard] = 周目级共享特殊牌池
#   TarotState (运行时)                          = 当前关动态状态
#
# 设计文档 §4.1.3 / §6.1 / §9.1
# =========================================================


# -------------------------
# 当前关
# -------------------------
## 当前关卡索引（在 RunConfig.stages 中）
var current_stage_index: int = 0


# -------------------------
# 牌堆状态
# -------------------------
## 牌堆中未翻的牌（塔罗牌 card_id 序列，顶在数组末尾, pop_back 弹顶）
var deck_pending: Array[String] = []

## 已翻未"消化"的牌（正在经历的入口节点链尚未结束的牌）
var deck_consuming: Array[String] = []

## 已翻完的牌历史（最早翻的在数组开头, 用于右方 UI 列表展示）
var deck_revealed: Array[String] = []

## 被操控效果剔除/丢弃的牌（本关不可再用, 区别于已消化牌）
var discarded_in_stage: Array[String] = []


# -------------------------
# 抽牌视图运行时状态 (Demo 1.4)
# -------------------------
## 候选池：上一次三选一中未被选中的牌（最多 2 张）
var candidate_pool: Array[String] = []

## 已选路径槽位：按选择顺序存放已选中的塔罗牌 card_id（线性路径）
var path_slots: Array[String] = []

## 当前展示给玩家的最多 3 张候选牌
var current_choices: Array[String] = []

## 本关是否已经抽过一次牌（用于区分首抽 3 张 / 后续 1+2）
var has_drawn_once: bool = false


# -------------------------
# 当前位置
# -------------------------
## 当前正在经历的塔罗牌 id（deck_consuming 顶, 空字符串=无）
var current_card_id: String = ""


# -------------------------
# 周目级特殊牌池副本
# -------------------------
## 从 RunConfig.special_tarot_pool duplicate 出的运行时副本（移除式: 被插入某关后从此池移除）
var special_tarot_pool: Array[TarotCard] = []


# -------------------------
# RNG
# -------------------------
## 本关 RNG（基于 run_seed 初始化, 仅用于洗牌, 保证可复现）
var stage_rng: RandomNumberGenerator = null


# -------------------------
# 唯一实例句柄（Demo 1.6）
# -------------------------
## 每张进入状态数组的牌分配唯一序号，避免"重复 card_id 相互覆盖"
## （如倒吊人 copy_cards 复制出的同名牌）。句柄格式: "<card_id>#<seq>"
var _next_seq: int = 0


# =========================================================
# 唯一实例句柄 (handle = "card_id#seq")
# =========================================================

## 句柄 → 原始 card_id（无 '#' 时原样返回；兼容旧存档/直接填写的裸 id）
static func card_id_of(handle: String) -> String:
	var i := handle.rfind("#")
	return handle.substr(0, i) if i >= 0 else handle


## 为一个 card_id 生成新的唯一句柄
func make_handle(card_id: String) -> String:
	_next_seq += 1
	return "%s#%d" % [card_id, _next_seq]


# =========================================================
# 关卡启动（洗牌）
# =========================================================

## 初始化下一关
## deck: 当前关 TarotDeck; run_seed: 周目种子; special_pool: RunConfig.special_tarot_pool 引用
## 调用方: RunState._handle_tarot_directive("$stage_end") / RunState.init()
func start_stage(deck: TarotDeck, run_seed: int, special_pool: Array[TarotCard]) -> void:
	if deck == null:
		push_error("[TarotState] start_stage: deck 为空")
		return
	# 清空所有运行时牌堆
	deck_pending.clear()
	deck_consuming.clear()
	deck_revealed.clear()
	discarded_in_stage.clear()
	current_card_id = ""
	# Demo 1.4: 清空抽牌视图状态
	candidate_pool.clear()
	path_slots.clear()
	current_choices.clear()
	has_drawn_once = false
	_next_seq = 0
	# 拷贝特殊牌池形成运行时副本
	special_tarot_pool = special_pool.duplicate()
	# 初始化本关 RNG（周目种子 + 关卡索引偏移，保证每关洗牌不同）
	stage_rng = RandomNumberGenerator.new()
	stage_rng.seed = run_seed + current_stage_index * 104729
	# 洗牌（含固定首尾 + 顺序约束）
	deck_pending = _shuffle_with_constraints(deck, stage_rng)
	Log.d("[TarotState] start_stage: %s (待翻牌=%d, special_pool=%d)" % [
		deck.deck_id, deck_pending.size(), special_tarot_pool.size()
	])


# =========================================================
# 翻牌
# =========================================================

## 翻开下一张牌（玩家点击牌堆时由 RunManager 调用）
## 返回 TarotCard; 若 deck_pending 空返回 null
## 调用方有责任读取返回值的 entry_node_id 并进入该节点
func reveal_next(deck: TarotDeck) -> TarotCard:
	if deck_pending.is_empty():
		Log.d("[TarotState] reveal_next: deck_pending 空, 无牌可翻")
		return null
	var handle: String = deck_pending.pop_back()
	var cid: String = card_id_of(handle)
	# 在 deck.cards / hidden_cards 中查
	var card: TarotCard = null
	if deck != null:
		card = deck.get_card_by_id(cid)
	# fallback: 从特殊池中找
	if card == null:
		for sc in special_tarot_pool:
			if sc != null and sc.card_id == cid:
				card = sc
				break
	# fallback: 可能在 hidden_cards 已经被 insert_card 取走的状态(此时 card_id 在 deck_pending 但不在 deck.get_card_by_id 范围), 实际上 insert_card 应是推 card_id 进 deck_pending, 而对 deck.hidden_cards 的移除完成 - 所以这里再 fallback 找已被移除的 hidden_card 应在 deck 失败后, 通过特殊池或 deck_hidden_cards 取出
	# 简化: 调用方保证 insert_card 时把所需 TarotCard 实例放进可查的位置
	if card == null:
		# 仍找不到 - 警告并跳过
		push_warning("[TarotState] reveal_next: 未找到 card 实例: %s (跳过)" % handle)
		return reveal_next(deck)   # 递归翻下一张
	deck_consuming.push_back(handle)
	current_card_id = handle
	return card


## 标记当前牌消化完毕（组末节点跳 $tarot_reveal 时由 RunState 调用）
func consume_current() -> void:
	if deck_consuming.is_empty():
		return
	var consumed: String = deck_consuming.pop_back()
	deck_revealed.push_back(consumed)
	current_card_id = ""
	Log.d("[TarotState] consume_current: %s (revealed 历史数=%d)" % [consumed, deck_revealed.size()])


## 关是否结束（已翻完且无 consuming 且无候选/当前选项）
func is_stage_complete() -> bool:
	return deck_pending.is_empty() and deck_consuming.is_empty() \
		and candidate_pool.is_empty() and current_choices.is_empty()


## 剩余未翻牌数
func get_pending_count() -> int:
	return deck_pending.size()


## 已翻开历史数（含正在经历的）
func get_revealed_count() -> int:
	return deck_revealed.size()


# =========================================================
# 抽牌视图：三选一 + 候选池 (Demo 1.4)
# =========================================================

## 抽取当前选项（最多 3 张）
## is_first_draw=true : 从 deck_pending 弹最多 3 张
## is_first_draw=false: 候选池全部 + 从 deck_pending 弹 1 张
## 返回 current_choices
func draw_choices(is_first_draw: bool) -> Array[String]:
	current_choices.clear()
	if is_first_draw:
		for _i in range(3):
			if deck_pending.is_empty():
				break
			current_choices.append(deck_pending.pop_back())
	else:
		# 候选池优先（最多 2 张）
		for id in candidate_pool:
			current_choices.append(id)
		candidate_pool.clear()
		# 再补 1 张新牌
		if not deck_pending.is_empty():
			current_choices.append(deck_pending.pop_back())
	has_drawn_once = true
	Log.d("[TarotState] draw_choices(first=%s): %d 张 → %s (pending 剩 %d)" % [
		is_first_draw, current_choices.size(), str(current_choices), deck_pending.size()
	])
	return current_choices


## 选中某张牌
## 未选中的 → candidate_pool；清空 current_choices
## add_to_path=true 时把选中牌追加到 path_slots
## 返回是否成功
func select_card(card_id: String, add_to_path: bool = true) -> bool:
	if not current_choices.has(card_id):
		push_warning("[TarotState] select_card: %s 不在当前选项中" % card_id)
		return false
	if add_to_path:
		path_slots.append(card_id)
	# 其余进入候选池：只移除【一个】匹配项。
	# ⚠ 牌堆可能含重复 card_id（倒吊人 copy_cards 会复制"死神/高塔"）。
	#   若按 `id != card_id` 全量过滤，会把重复的同 id 牌一并丢掉，
	#   导致"选 1 张 → 候选池少 2 张"（三选一退化成二选一）。
	candidate_pool.clear()
	var removed_one := false
	for id in current_choices:
		if not removed_one and id == card_id:
			removed_one = true
			continue
		candidate_pool.append(id)
	current_choices.clear()
	Log.d("[TarotState] select_card: %s → path(%d), 候选池=%d (add_to_path=%s)" % [
		card_id, path_slots.size(), candidate_pool.size(), add_to_path
	])
	return true


## 新抽牌流程：选中后登记为当前结算中的牌（进入 deck_consuming 并设 current_card_id）
func begin_resolve(handle: String) -> void:
	if handle.is_empty():
		return
	if not deck_consuming.has(handle):
		deck_consuming.push_back(handle)
	current_card_id = handle


## 当前选项
func get_choices() -> Array[String]:
	return current_choices


## 候选池
func get_candidate_pool() -> Array[String]:
	return candidate_pool


## 已选路径
func get_path_slots() -> Array[String]:
	return path_slots


## 是否本关第一次抽牌
func is_first_draw() -> bool:
	return not has_drawn_once


## 是否还有牌可抽（deck_pending 或候选池非空）
func has_choices_available() -> bool:
	return not deck_pending.is_empty() or not candidate_pool.is_empty()


## 在当前选项中找"优先剧情牌"的 card_id（最早的重要剧情牌）
## 重要 = is_stage_start 或 is_story；无则返回空串
func get_priority_choice(deck: TarotDeck) -> String:
	if deck == null:
		return ""
	for id in current_choices:
		var card: TarotCard = deck.get_card_by_id(card_id_of(id))
		if card == null:
			continue
		if card.is_stage_start or card.is_story:
			return id
	return ""


## candidate_pool 是否含某 id
func has_candidate(card_id: String) -> bool:
	return card_id in candidate_pool


# =========================================================
# 特殊牌池（移除式）
# =========================================================

## 从 special_tarot_pool 按 id 找牌（用后移除）
## 返回 TarotCard; 未找到返回 null
func take_special_card(card_id: String) -> TarotCard:
	for i in range(special_tarot_pool.size()):
		if special_tarot_pool[i] != null and special_tarot_pool[i].card_id == card_id:
			var card := special_tarot_pool[i]
			special_tarot_pool.remove_at(i)
			return card
	return null


## 按 id 查共享特殊牌（不移除，可重复使用）
func find_special_card(card_id: String) -> TarotCard:
	for c in special_tarot_pool:
		if c != null and c.card_id == card_id:
			return c
	return null


## 从 special_tarot_pool 按 tag 找牌（用后移除, 取首个匹配）
func take_special_card_by_tag(tag: String) -> TarotCard:
	for i in range(special_tarot_pool.size()):
		if special_tarot_pool[i] != null and special_tarot_pool[i].has_tag(tag):
			var card := special_tarot_pool[i]
			special_tarot_pool.remove_at(i)
			return card
	return null


## 按 tag 查共享特殊牌（不移除，取首个匹配）
func find_special_card_by_tag(tag: String) -> TarotCard:
	for c in special_tarot_pool:
		if c != null and c.has_tag(tag):
			return c
	return null


## special_tarot_pool 是否含某 id（不移除, 检查用）
func has_special_card(card_id: String) -> bool:
	for c in special_tarot_pool:
		if c != null and c.card_id == card_id:
			return true
	return false


# =========================================================
# 存档
# =========================================================

## 导出存档数据（只存 id, TarotCard 实例通过 RunConfig 反查）
func export_save() -> Dictionary:
	var special_pool_ids: Array[String] = []
	for c in special_tarot_pool:
		if c != null:
			special_pool_ids.append(c.card_id)
	return {
		"current_stage_index": current_stage_index,
		"next_seq": _next_seq,
		"deck_pending": deck_pending.duplicate(),
		"deck_consuming": deck_consuming.duplicate(),
		"deck_revealed": deck_revealed.duplicate(),
		"discarded_in_stage": discarded_in_stage.duplicate(),
		"current_card_id": current_card_id,
		"special_tarot_pool_ids": special_pool_ids,
		# Demo 1.4 抽牌视图字段（旧存档缺省时按空处理，向后兼容）
		"candidate_pool": candidate_pool.duplicate(),
		"path_slots": path_slots.duplicate(),
		"current_choices": current_choices.duplicate(),
		"has_drawn_once": has_drawn_once,
		"stage_rng_state": str(stage_rng.state) if stage_rng != null else "",
	}


## 从存档恢复（用 RunConfig 反查 TarotCard 实例）
func load_from_save(data: Dictionary, run_config: RunConfig, run_seed: int = 0) -> void:
	current_stage_index = int(data.get("current_stage_index", 0))
	_next_seq = 0
	_restore_ids(deck_pending, data.get("deck_pending", []))
	_restore_ids(deck_consuming, data.get("deck_consuming", []))
	_restore_ids(deck_revealed, data.get("deck_revealed", []))
	_restore_ids(discarded_in_stage, data.get("discarded_in_stage", []))
	_restore_ids(candidate_pool, data.get("candidate_pool", []))
	_restore_ids(path_slots, data.get("path_slots", []))
	_restore_ids(current_choices, data.get("current_choices", []))
	current_card_id = str(data.get("current_card_id", ""))
	# 扫描已加载句柄的最大序号，避免后续 make_handle 与旧句柄冲突
	for arr in [deck_pending, deck_consuming, deck_revealed, discarded_in_stage, candidate_pool, path_slots, current_choices]:
		for h in arr:
			var i: int = str(h).rfind("#")
			if i >= 0:
				_next_seq = maxi(_next_seq, int(str(h).substr(i + 1)))
	var ci: int = current_card_id.rfind("#")
	if ci >= 0:
		_next_seq = maxi(_next_seq, int(current_card_id.substr(ci + 1)))
	# 旧存档无 '#' 的裸 card_id → 迁移为句柄（向后兼容，不再因重复 id 丢牌）
	for arr in [deck_pending, deck_consuming, deck_revealed, discarded_in_stage, candidate_pool, path_slots, current_choices]:
		for i in range(arr.size()):
			if not str(arr[i]).contains("#"):
				arr[i] = make_handle(str(arr[i]))
	if not current_card_id.is_empty() and not current_card_id.contains("#"):
		current_card_id = make_handle(current_card_id)
	has_drawn_once = bool(data.get("has_drawn_once", false))
	# special_tarot_pool 从 RunConfig.special_tarot_pool 重建（按 saved ids 过滤）
	special_tarot_pool.clear()
	var saved_ids: Array = data.get("special_tarot_pool_ids", [])
	if run_config != null:
		for card in run_config.special_tarot_pool:
			if card != null and card.card_id in saved_ids:
				special_tarot_pool.append(card)
	# 初始化 RNG：优先恢复存档状态；旧档按周目种子 + 关卡偏移重建
	stage_rng = RandomNumberGenerator.new()
	var saved_rng_state := str(data.get("stage_rng_state", ""))
	if not saved_rng_state.is_empty():
		stage_rng.state = saved_rng_state.to_int()
	else:
		stage_rng.seed = run_seed + current_stage_index * 104729
	Log.d("[TarotState] load_from_save: stage=%d, pending=%d, consuming=%d, revealed=%d, special=%d" % [
		current_stage_index, deck_pending.size(), deck_consuming.size(),
		deck_revealed.size(), special_tarot_pool.size()
	])


## 从存档原样读入字符串数组（句柄/裸 id 均可，后续统一迁移）
func _restore_ids(arr: Array[String], raw) -> void:
	arr.clear()
	for id in raw:
		arr.append(str(id))


# =========================================================
# 内部实现：洗牌算法（§6.1）
# =========================================================

## 带固定首尾 + 顺序约束的洗牌
## 返回 Array[String] (card_id 序列, 顶在数组末尾, pop_back 弹 start 牌)
## 算法：
##   1. 找 start (is_stage_start) 固定首位, end (is_stage_end) 固定末位
##   2. 其余牌入 middle_pool
##   3. Fisher-Yates + 拒绝采样 (100 次)
##   4. 检查 order_constraints; 第一个满足的接受
##   5. 100 次内未找到 → 退化用原顺序
##   6. 组装结果: [end, middle_reversed, start] —— 顶在数组末尾
##      (pop_back 先弹 start, 然后中间倒着挨个翻, 最后 end)
func _shuffle_with_constraints(deck: TarotDeck, rng: RandomNumberGenerator) -> Array[String]:
	if deck == null or deck.cards.is_empty():
		push_warning("[TarotState] _shuffle: deck 空")
		return []
	# 1. 找 start / end / middle
	var start_card: TarotCard = null
	var end_card: TarotCard = null
	var middle_pool: Array[TarotCard] = []
	for c in deck.cards:
		if c == null:
			continue
		if c.is_stage_start:
			if start_card != null:
				push_warning("[TarotState] _shuffle: 多张 is_stage_start, 仅取首张")
				continue
			start_card = c
		elif c.is_stage_end:
			if end_card != null:
				push_warning("[TarotState] _shuffle: 多张 is_stage_end, 仅取首张")
				continue
			end_card = c
		else:
			middle_pool.append(c)
	if start_card == null:
		push_warning("[TarotState] _shuffle: 无 is_stage_start 牌")
	if end_card == null:
		push_warning("[TarotState] _shuffle: 无 is_stage_end 牌")
	# 2. Fisher-Yates + 拒绝采样
	var constraints := deck.order_constraints
	var candidate: Array[TarotCard] = middle_pool.duplicate()
	var attempts := 0
	while attempts < 100:
		attempts += 1
		candidate = middle_pool.duplicate()
		# Fisher-Yates 洗牌
		for i in range(candidate.size() - 1, 0, -1):
			var j: int = rng.randi_range(0, i)
			var tmp: TarotCard = candidate[i]
			candidate[i] = candidate[j]
			candidate[j] = tmp
		if _check_constraints(candidate, constraints):
			break
	if not _check_constraints(candidate, constraints):
		# 退化: 用 middle_pool 原顺序
		candidate = middle_pool.duplicate()
		push_warning("[TarotState] _shuffle: 100 次洗牌未满足约束, 退化用原顺序")
	# 3. 组装结果：数组末尾 = 牌堆顶（先翻）
	#    期望 pop_back 顺序 = start → candidate[0] → ... → end
	var result: Array[String] = []
	if end_card != null:
		result.push_back(make_handle(end_card.card_id))   # 数组开头 = 牌堆底
	var reversed_candidate: Array[TarotCard] = candidate.duplicate()
	reversed_candidate.reverse()
	for c in reversed_candidate:
		result.push_back(make_handle(c.card_id))
	if start_card != null:
		result.push_back(make_handle(start_card.card_id))   # 数组末尾 = 牌堆顶 (start 先翻)
	Log.d("[TarotState] _shuffle: result 顺序 (顶→底): %s" % str(result))
	return result


## 检查 candidate 是否满足 order_constraints
## candidate: TarotCard 序列 (索引 i 越大 = 翻得越晚)
## order_constraints: [{before: id, after: id}] 含义: before 应在 after 之前翻 = before 的索引 < after 的索引
## 注意: 仅检查 middle_pool 元素, 不查 start/end
func _check_constraints(candidate: Array[TarotCard], constraints: Array[Dictionary]) -> bool:
	if constraints.is_empty():
		return true
	var pos: Dictionary = {}
	for i in range(candidate.size()):
		if candidate[i] != null:
			pos[candidate[i].card_id] = i
	for c in constraints:
		var before_id: String = str(c.get("before", ""))
		var after_id: String = str(c.get("after", ""))
		if before_id.is_empty() or after_id.is_empty():
			continue
		if not pos.has(before_id) or not pos.has(after_id):
			continue   # 不在 candidate 中(如 start/end)的 id 忽略
		var before_pos: int = int(pos[before_id])
		var after_pos: int = int(pos[after_id])
		# before 应在 after 之前 → before 索引 < after 索引
		if before_pos >= after_pos:
			return false
	return true