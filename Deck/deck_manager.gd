class_name DeckManager
extends Node

# =========================================================
# 牌堆管理器
# 职责：管理"就绪牌堆"和"弃牌堆"，提供统一的抽/弃牌入口
# 对标教程的 CardPile + CharacterStats 中的牌堆逻辑
# =========================================================

const CardTransformScript := preload("res://Core/Cards/card_transform.gd")
const CardTransformServiceScript := preload("res://Core/Cards/card_transform_service.gd")
const CardStatusServiceScript := preload("res://Core/Cards/card_status_service.gd")


# -------------------------
# 牌堆
# -------------------------
# 就绪牌堆（玩家可抽的牌）
var draw_pile: Array = []
# 弃牌堆（已打出的牌）
var discard_pile: Array = []
# 销毁区（永久损失的牌，不可恢复）
var destroyed_pile: Array = []


# =========================================================
# 初始化
# =========================================================

# 初始化牌堆（从牌组复制）
# discard_data / destroyed_data 可选 — 战斗间跨战斗持久化用
func init_deck(deck_data: Array, discard_data: Array = [], destroyed_data: Array = []) -> void:
	# 复制一份，避免修改原始数据
	draw_pile = deck_data.duplicate()
	# 洗牌
	shuffle_draw_pile()
	# 跨战斗持久的弃牌堆和销毁堆（战斗间不丢失）
	discard_pile = discard_data.duplicate()
	destroyed_pile = destroyed_data.duplicate()
	# 广播初始数量
	_update_deck_count()
	Log.d("[DeckManager] 初始化完成：就绪牌堆=%d, 弃牌堆=%d, 销毁堆=%d" % [draw_pile.size(), discard_pile.size(), destroyed_pile.size()])
	Events.append_battle_log("牌堆初始化：抽牌堆=%d, 弃牌堆=%d" % [draw_pile.size(), discard_pile.size()], "HAND")


# =========================================================
# 抽牌
# =========================================================

# 从就绪牌堆抽一张牌（从顶部抽）
func draw_card():
	# 当前规则：抽牌堆为空则直接抽牌失败（与弃牌堆无关）
	if draw_pile.is_empty():
		Log.d("[DeckManager] 抽牌失败：就绪牌堆为空")
		Events.append_battle_log("抽牌失败：抽牌堆为空", "HAND")
		Events.draw_failed.emit()
		return null
	
	# 抽牌（从数组头部取出）
	var card = draw_pile.pop_front()
	_update_deck_count()
	Log.d("[DeckManager] 抽1张：就绪牌堆=%d, 弃牌堆=%d" % [draw_pile.size(), discard_pile.size()])
	Events.append_battle_log("抽1张：抽牌堆=%d, 弃牌堆=%d" % [draw_pile.size(), discard_pile.size()], "HAND")
	Events.card_drawn.emit(card)
	return card


# =========================================================
# 弃牌
# =========================================================

# 将一张牌放入弃牌堆
# 进入弃牌堆前，先让“直到进入弃牌堆”的变化过期
func discard_card(card, reason: String = "unknown") -> void:
	if card is CardInstance:
		CardTransformServiceScript.expire_card(
			card, CardTransformScript.Duration.UNTIL_DISCARD, true
		)
		CardStatusServiceScript.expire_card(
			card, CardTransformScript.Duration.UNTIL_DISCARD
		)
	discard_pile.append(card)
	_update_deck_count()
	Log.d("[DeckManager] 弃1张：就绪牌堆=%d, 弃牌堆=%d" % [draw_pile.size(), discard_pile.size()])
	Events.append_battle_log("弃1张：抽牌堆=%d, 弃牌堆=%d" % [draw_pile.size(), discard_pile.size()], "HAND")
	Events.card_discarded.emit(card, reason)


# =========================================================
# 洗牌
# =========================================================

# 洗乱就绪牌堆
func shuffle_draw_pile() -> void:
	RunManager.shuffle_array(draw_pile)


# =========================================================
# 销毁
# =========================================================

## 将一张牌移入销毁区（永久损失）
func destroy_card(card) -> void:
	destroyed_pile.append(card)
	_update_deck_count()
	Log.d("[DeckManager] 销毁1张：销毁区=%d" % destroyed_pile.size())
	Events.append_battle_log("销毁1张牌（永久损失）：销毁区=%d" % destroyed_pile.size(), "HAND")
	Events.card_destroyed.emit(card)


## 从弃牌堆中销毁指定数量的牌
## 返回实际销毁数量
func destroy_cards_from_discard(count: int) -> int:
	var actual := mini(count, discard_pile.size())
	for _i in range(actual):
		var card = discard_pile.pop_back()
		destroyed_pile.append(card)
		Events.card_destroyed.emit(card)
	_update_deck_count()
	if actual > 0:
		Log.d("[DeckManager] 销毁%d张：弃牌堆=%d, 销毁区=%d" % [actual, discard_pile.size(), destroyed_pile.size()])
		Events.append_battle_log("从弃牌堆销毁%d张" % actual, "HAND")
	return actual


# =========================================================
# 广播
# =========================================================

## 暴露手牌管理器引用（供 CorruptionEffect 等效果使用）
func get_hand_manager():
	if Engine.get_main_loop() == null:
		return null
	var root = Engine.get_main_loop().get("root") as Node
	if root == null:
		return null
	if not root.has_node("Events"):
		return null
	# 通过 PlayerController 获取 hand_manager 引用
	var pc: Node = _find_player_controller()
	if pc and pc.has_method("get_hand_manager"):
		return pc.get_hand_manager()
	return null


func _find_player_controller() -> Node:
	var root = Engine.get_main_loop().get("root") as Node
	if root == null:
		return null
	# 遍历场景树找 PlayerController
	var battle = root.get_node_or_null("Battle")
	if battle:
		return battle.get_node_or_null("PlayerController")
	return null


## 广播牌堆数量变化
func _update_deck_count() -> void:
	Events.deck_count_changed.emit(draw_pile.size(), discard_pile.size())
	Events.destroy_count_changed.emit(destroyed_pile.size())
