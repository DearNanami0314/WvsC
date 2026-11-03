class_name CardData
extends Resource

# =========================================================
# 卡牌数据（对标教程 custom_resources/card.gd 的写法）
# Demo 0.3 Phase 1：扩展为完整的卡牌模板
# =========================================================

enum Suit {SPADE, HEART, CLUB, DIAMOND}

enum CardType {
	NORMAL,
	PASSIVE_HOLD,
	PASSIVE_TRIGGER,
	ACTIVE,
	BIG_JOKER,
	SMALL_JOKER,
}

enum Rarity {
	COMMON,
	UNCOMMON,
	RARE,
	LEGENDARY,
}

@export_group("Card Attributes")
@export var id: String
@export var suit: Suit
@export_range(1, 13) var rank: int = 1
@export var cost: int = 0
@export var card_type: CardType = CardType.NORMAL

@export_group("Card Visuals")
@export var display_name: String
@export_multiline var description: String
@export var art: Texture2D

@export_group("Card Tags")
@export var tags: PackedStringArray = PackedStringArray()
@export var special_skill_id: String = ""
@export var rarity: Rarity = Rarity.COMMON

@export_group("Special Behavior")
## 特殊牌行为（JQK/Joker）。普通牌为 null。
@export var special: CardSpecialData


func get_suit_symbol() -> String:
	match suit:
		Suit.SPADE:
			return "♠"
		Suit.HEART:
			return "♥"
		Suit.CLUB:
			return "♣"
		Suit.DIAMOND:
			return "♦"
		_:
			return "?"


func get_rank_text() -> String:
	match rank:
		1:
			return "A"
		11:
			return "J"
		12:
			return "Q"
		13:
			return "K"
		_:
			return str(rank)


func get_short_text() -> String:
	return "%s%s" % [get_suit_symbol(), get_rank_text()]


func is_normal() -> bool:
	return card_type == CardType.NORMAL


func is_jqk() -> bool:
	return card_type in [
		CardType.PASSIVE_HOLD,
		CardType.PASSIVE_TRIGGER,
		CardType.ACTIVE,
	]


func is_joker() -> bool:
	return card_type in [CardType.BIG_JOKER, CardType.SMALL_JOKER]


func is_face_card() -> bool:
	return rank >= 11 and rank <= 13
