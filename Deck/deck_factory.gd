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
# 卡牌注册表（由 addons/csv_tres 自动生成；增删卡牌后重新生成即可）
# -------------------------
const _CARD_REGISTRY := preload("res://Generated/card_registry.gd")


## 特殊牌（JQK，不含大小王）
static func _special_cards() -> Array:
	var out: Array = []
	for id in _CARD_REGISTRY.all_entries().keys():
		var c = _CARD_REGISTRY.get_entry(str(id))
		if c is CardData and not _is_joker(c):
			out.append(c)
	return out


## 大小王（独立系统，不进入常规牌组）
static func _joker_cards() -> Dictionary:
	var out := {}
	for id in _CARD_REGISTRY.all_entries().keys():
		var c = _CARD_REGISTRY.get_entry(str(id))
		if c is CardData and _is_joker(c):
			out[str(c.id)] = c
	return out


static func _is_joker(c) -> bool:
	return c != null and (c.card_type == CardData.CardType.BIG_JOKER or c.card_type == CardData.CardType.SMALL_JOKER)

# 基础牌 id 模式："{suit_int}_{rank}"（如 "0_1" / "3_10"）
const _BASE_ID_PATTERN := "^([0-3])_([0-9]+)$"


# =========================================================
# 公开接口
# =========================================================

## 根据 id 查询 CardData（用于存档反序列化）
## 返回新构造的 CardData 引用（基础牌会调用 _make_base_card 实时生成）；
## 调用方需自行用 CardInstance.from_template 包装为独立实例。
## 未找到时返回 null。
static func get_card_by_id(card_id: String) -> CardData:
	if card_id.is_empty():
		return null

	# 1. 基础牌：id 形如 "{suit}_{rank}"
	var regex := RegEx.new()
	regex.compile(_BASE_ID_PATTERN)
	var m := regex.search(card_id)
	if m != null:
		var suit := int(m.get_string(1))
		var rank := int(m.get_string(2))
		if rank < 1 or rank > 10:
			push_warning("[DeckFactory] 无效基础牌 rank: %s" % card_id)
			return null
		return _make_base_card(suit, rank)

	# 2. JQK 特殊牌 + 大小王（注册表）
	var c = _CARD_REGISTRY.get_entry(card_id)
	if c is CardData:
		return c

	push_warning("[DeckFactory] 未找到卡牌 id: %s" % card_id)
	return null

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


## 构建完整 52 张扑克牌（A-K × 4 花色，无大小王，全部普通牌）
## 用于怪物牌堆：怪物也需要 J/Q/K 参与牌型，但它们是普通牌（无 special 行为）
static func build_full_poker_deck() -> Array:
	var deck: Array = []
	for suit in CardData.Suit.values():
		for rank in range(1, 14):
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
	for card in _special_cards():
		if card is CardData:
			deck.append(CardInstance.from_template(card))
			loaded += 1
		else:
			push_warning("[DeckFactory] 跳过非 CardData 资源: %s" % str(card))

	if loaded > 0:
		Log.d("[DeckFactory] 加载了 %d 张特殊牌" % loaded)
