class_name DeckFactory
extends RefCounted

# =========================================================
# 牌组工厂
# 职责：
#   - 按 CharacterData.starting_deck 构建玩家初始牌组
#   - 按 id 查回 CardData（优先注册表，兼容旧存档的基础牌 id）
#   - 为怪物牌堆生成临时 A~K（不表化、不保存）
#
# 设计变化（Demo 1.7）：
#   - 玩家初始牌不再程序生成，也不再把所有特殊牌自动塞入牌组
#   - A~10 普通牌改为 Data/Cards/*.tres，由 cards.csv 导入
#   - 角色在 characters.csv 的 starting_deck 列决定带哪些牌
# =========================================================

const _CARD_REGISTRY := preload("res://Generated/card_registry.gd")

# 旧存档基础牌 id 形如 "{suit_int}_{rank}"（如 "0_1" / "3_10"）
const _LEGACY_BASE_ID_PATTERN := "^([0-3])_([0-9]+)$"
const _SUIT_NAMES := ["spades", "hearts", "clubs", "diamonds"]


# =========================================================
# 公开接口
# =========================================================

## 根据 id 查询 CardData
## 1) 优先查注册表（新 id：spades_a / spades_2 / ...）
## 2) 兼容旧存档的 "0_1" 形式，映射到新 id
## 未找到时返回 null。
static func get_card_by_id(card_id: String) -> CardData:
	if card_id.is_empty():
		return null

	var c = _CARD_REGISTRY.get_entry(card_id)
	if c is CardData:
		return c

	var legacy_id := _legacy_id_to_readable(card_id)
	if not legacy_id.is_empty():
		c = _CARD_REGISTRY.get_entry(legacy_id)
		if c is CardData:
			Log.d("[DeckFactory] 旧 id 兼容: %s → %s" % [card_id, legacy_id])
			return c

	push_warning("[DeckFactory] 未找到卡牌 id: %s" % card_id)
	return null


## 按角色配置构建初始牌组（只读 starting_deck，不再自动追加特殊牌）
static func build_character_deck(data: CharacterData) -> Array:
	var deck: Array = []
	if data == null:
		push_warning("[DeckFactory] build_character_deck 收到 null")
		return deck
	if data.starting_deck.is_empty():
		push_warning("[DeckFactory] %s 的 starting_deck 为空" % data.id)
		return deck

	for card in data.starting_deck:
		if card == null:
			continue
		var inst := CardInstance.from_template(card)
		if inst != null:
			deck.append(inst)

	Log.d("[DeckFactory] 角色牌组构建完成: role=%s, 总计=%d" % [data.id, deck.size()])
	return deck


## 无角色上下文时的兜底牌组（测试/异常路径）
static func build_starting_deck() -> Array:
	var default_char := load("res://Data/merlin.tres") as CharacterData
	if default_char != null and not default_char.starting_deck.is_empty():
		return build_character_deck(default_char)
	push_warning("[DeckFactory] 无法读取默认角色 merlin，回退到 40 张普通牌")
	return build_base_deck()


## 仅普通牌 A~10（从注册表读取，供测试/工具使用）
static func build_base_deck() -> Array:
	var deck: Array = []
	for id in _CARD_REGISTRY.all_entries().keys():
		var c = _CARD_REGISTRY.get_entry(str(id))
		if not (c is CardData):
			continue
		if c.card_type != CardData.CardType.NORMAL:
			continue
		if c.rank < 1 or c.rank > 10:
			continue
		var inst := CardInstance.from_template(c)
		if inst != null:
			deck.append(inst)
	return deck


## 构建完整 52 张扑克牌（A-K × 4 花色，无大小王，全部普通牌）
## 仅用于怪物牌堆：怪物需要 J/Q/K 参与牌型，但它们是临时牌（无 special、不存档）
static func build_full_poker_deck() -> Array:
	var deck: Array = []
	for suit in CardData.Suit.values():
		for rank in range(1, 14):
			deck.append(_make_base_card(suit, rank))
	return deck


## 纯偶数牌堆：2/4/6/8/10/Q × 4 花色，共 24 张
## 用于「连结」词条
static func build_even_poker_deck() -> Array:
	var deck: Array = []
	for suit in CardData.Suit.values():
		for rank in [2, 4, 6, 8, 10, 12]:
			deck.append(_make_base_card(suit, rank))
	return deck


# =========================================================
# 内部实现
# =========================================================

## 旧存档兼容："{suit_int}_{rank}" → "{suit_name}_{a|2..10}"
static func _legacy_id_to_readable(card_id: String) -> String:
	var regex := RegEx.new()
	regex.compile(_LEGACY_BASE_ID_PATTERN)
	var m := regex.search(card_id)
	if m == null:
		return ""
	var suit := int(m.get_string(1))
	var rank := int(m.get_string(2))
	if suit < 0 or suit >= _SUIT_NAMES.size():
		return ""
	if rank < 1 or rank > 10:
		return ""
	var rank_text := "a" if rank == 1 else str(rank)
	return "%s_%s" % [_SUIT_NAMES[suit], rank_text]


## 创建一张临时基础牌（仅怪物牌堆使用，不写入注册表/存档）
static func _make_base_card(suit: int, rank: int) -> CardData:
	var card := CardData.new()
	card.suit = suit as CardData.Suit
	card.rank = rank
	card.id = "%d_%d" % [suit, rank]
	card.display_name = card.get_short_text()
	return CardInstance.from_template(card)
