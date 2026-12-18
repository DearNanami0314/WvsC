class_name HandManager
extends Node

# =========================================================
# 手牌管理器
# 职责：管理玩家当前手牌，提供增删/上限检查功能
# 与 UI 层解耦，只处理数据不管表现
# =========================================================


# -------------------------
# 手牌数据
# -------------------------
# 当前手牌列表
var cards: Array = []


func _ready() -> void:
	Events.card_transformed.connect(_on_card_transformed)


## 手牌被变牌后重新渲染（牌型提示也会一起刷新）
func _on_card_transformed(card, _transform) -> void:
	if cards.has(card):
		Events.hand_changed.emit(cards.duplicate())


# -------------------------
# 引用
# -------------------------
# 牌堆管理器（用于抽牌/弃牌）
var deck_manager: DeckManager


# =========================================================
# 手牌操作
# =========================================================

# 初始化
func setup(deck_mgr: DeckManager) -> void:
	deck_manager = deck_mgr


# 添加一张牌到手牌
func add_card(card) -> void:
	cards.append(card)
	Log.d("[HandManager] 手牌 +1，当前: %d" % cards.size())
	Log.d("[DBG-HandMgr] add_card → hand_changed.emit, 手牌数=%d" % cards.size())
	Events.hand_changed.emit(cards.duplicate())


# 从手牌移除一张牌（打出时调用）
func remove_card(card) -> void:
	var idx = cards.find(card)
	if idx >= 0:
		cards.remove_at(idx)
		Log.d("[DBG-HandMgr] remove_card → hand_changed.emit, 手牌数=%d" % cards.size())
		Events.hand_changed.emit(cards.duplicate())


# 弃置所有手牌（回合结束时）
## 随机弃 1 张手牌（束缚等状态用）；空手返回 false
func discard_one_random(reason: String = "status") -> bool:
	if cards.is_empty():
		return false
	var idx := RunManager.rand_int(cards.size())
	var card = cards.pop_at(idx)
	if deck_manager != null:
		deck_manager.discard_card(card, reason)
	Events.hand_changed.emit(cards.duplicate())
	Log.d("[HandManager] 随机弃 1 张手牌 (reason=%s)，当前: %d" % [reason, cards.size()])
	return true


## 随机弃 1 张手牌，排除指定牌（如本次打出的牌）；无候选返回 false
func discard_one_random_excluding(exclude_cards: Array, reason: String = "status") -> bool:
	var candidates: Array = []
	for i in range(cards.size()):
		if not exclude_cards.has(cards[i]):
			candidates.append(i)
	if candidates.is_empty():
		return false
	var idx: int = candidates[RunManager.rand_int(candidates.size())]
	var card = cards.pop_at(idx)
	if deck_manager != null:
		deck_manager.discard_card(card, reason)
	Events.hand_changed.emit(cards.duplicate())
	Log.d("[HandManager] 随机弃 1 张手牌 (reason=%s)，当前: %d" % [reason, cards.size()])
	return true


func discard_all() -> void:
	if cards.is_empty():
		Log.d("[HandManager] 回合结束时无手牌可弃")
		Events.hand_changed.emit(cards.duplicate())
		Events.player_hand_discarded.emit()
		return

	Log.d("[HandManager] 开始弃牌，共 %d 张" % cards.size())
	while not cards.is_empty():
		var card = cards.pop_front()
		deck_manager.discard_card(card)
		Events.hand_changed.emit(cards.duplicate())
	Log.d("[HandManager] 弃牌完成，当前手牌: %d" % cards.size())
	Events.player_hand_discarded.emit()


# 检查是否可添加手牌（未达上限）
func can_add_card() -> bool:
	return true  # MVP 暂不设限，后续可接入 GameConfig.max_hand_size


# 获取手牌数量
func get_card_count() -> int:
	return cards.size()


# 获取所有手牌
func get_cards() -> Array:
	return cards.duplicate()


## 理牌：按 rank 降序，相同 rank 按花色 ♠♥♣♦ 排序
func sort_hand() -> void:
	cards.sort_custom(_compare_cards)
	Log.d("[HandManager] 理牌完成，当前 %d 张" % cards.size())
	Events.hand_changed.emit(cards.duplicate())


## 排序比较：rank 大的在前，rank 相同则 suit 小的(♠=0)在前
func _compare_cards(a, b) -> bool:
	if a.rank != b.rank:
		return a.rank > b.rank
	return int(a.suit) < int(b.suit)
