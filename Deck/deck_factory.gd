class_name DeckFactory
extends RefCounted

# =========================================================
# 牌组工厂
# 职责：构建初始牌组 — 循环生成 40 张基础 A~10
#        + 从 Data/Cards/ 加载特殊牌（JQK）
# 数据驱动：增删特殊牌只需新建/删除 .tres 文件
#
# 注意：特殊牌用 preload 硬编码引用，不依赖 DirAccess 扫描目录。
# 原因：DirAccess.open("res://...") 在导出的 exe 中可能无法列举
# PCK 内的 .tres 文件，导致特殊牌（含♠J）在 exe 中丢失。
# =========================================================

# -------------------------
# 特殊牌 preload 引用（新增/删除特殊牌时在这里增删一行）
# -------------------------
const SPECIAL_CARDS: Array = [
	preload("res://Data/Cards/spades_j.tres"),
	preload("res://Data/Cards/hearts_j.tres"),
	preload("res://Data/Cards/clubs_j.tres"),
	preload("res://Data/Cards/diamonds_j.tres"),
	preload("res://Data/Cards/spades_q.tres"),
	preload("res://Data/Cards/hearts_q.tres"),
	preload("res://Data/Cards/clubs_q.tres"),
	preload("res://Data/Cards/diamonds_q.tres"),
	preload("res://Data/Cards/spades_k.tres"),
	preload("res://Data/Cards/hearts_k.tres"),
	preload("res://Data/Cards/clubs_k.tres"),
	preload("res://Data/Cards/diamonds_k.tres"),
]


# =========================================================
# 公开接口
# =========================================================

## 构建起始牌组（40 张 A~10 + 所有特殊牌）
static func build_starting_deck() -> Array:
	var deck: Array = []

	# 基础 40 张：4 花色 × A~10（rank 1~10）
	for suit in CardData.Suit.values():
		for rank in range(1, 11):
			deck.append(_make_base_card(suit, rank))

	# 特殊牌：从 preload 列表加载
	_load_special_cards(deck)

	Log.d("[DeckFactory] 起始牌组构建完成: 基础=%d, 特殊=%d, 总计=%d" \
		% [40, deck.size() - 40, deck.size()])
	return deck


## 单独构建基础牌（不包含特殊牌），用于纯基础测试
static func build_base_deck() -> Array:
	var deck: Array = []
	for suit in CardData.Suit.values():
		for rank in range(1, 11):
			deck.append(_make_base_card(suit, rank))
	return deck


## 从 CharacterData 构建角色牌组（A~10基础牌 + JQK特殊牌）
## 大小王不加入牌组，由 CharacterStats 独立持有（左下角图标系统）
static func build_character_deck(_char_data: CharacterData) -> Array:
	var deck: Array = []

	# 生成 40 张基础牌（A~10 × 4 花色）
	for suit in CardData.Suit.values():
		for rank in range(1, 11):
			deck.append(_make_base_card(suit, rank))

	# JQK 特殊牌（从 preload 列表加载）
	_load_special_cards(deck)

	Log.d("[DeckFactory] 角色牌组构建完成: 总计=%d (不含大小王)" % deck.size())
	return deck


# =========================================================
# 内部实现
# =========================================================

## 创建一张基础牌（A~10，普通类型）
static func _make_base_card(suit: int, rank: int) -> CardData:
	var card := CardData.new()
	card.suit = suit as CardData.Suit
	card.rank = rank
	card.id = "%d_%d" % [suit, rank]
	card.display_name = card.get_short_text()
	# 包装为独立实例
	return CardInstance.from_template(card)


## 从 preload 列表加载特殊牌，包装为独立实例
## 用 preload 而非 DirAccess 扫描，确保导出 exe 后特殊牌不丢失
static func _load_special_cards(deck: Array) -> void:
	var loaded := 0
	for card in SPECIAL_CARDS:
		if card is CardData:
			deck.append(CardInstance.from_template(card))
			loaded += 1
		else:
			push_warning("[DeckFactory] 跳过非 CardData 资源: %s" % str(card))

	if loaded > 0:
		Log.d("[DeckFactory] 加载了 %d 张特殊牌" % loaded)
