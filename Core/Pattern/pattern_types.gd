class_name PatternTypes
extends RefCounted

# =========================================================
# 牌型枚举（Demo 0.3 Phase 1）
# =========================================================

enum Type {
	INVALID,
	SINGLE,
	PAIR,
	THREE_OF_A_KIND,
	STRAIGHT,
	FLUSH,
	FULL_HOUSE,
	FOUR_OF_A_KIND,
}


static func to_text(pattern_type: Type) -> String:
	match pattern_type:
		Type.SINGLE:
			return "单张"
		Type.PAIR:
			return "对子"
		Type.THREE_OF_A_KIND:
			return "三条"
		Type.STRAIGHT:
			return "顺子"
		Type.FLUSH:
			return "同花"
		Type.FULL_HOUSE:
			return "葫芦"
		Type.FOUR_OF_A_KIND:
			return "四条"
		_:
			return "无效牌型"


static func get_priority(pattern_type: Type) -> int:
	match pattern_type:
		Type.FOUR_OF_A_KIND:
			return 7
		Type.FULL_HOUSE:
			return 6
		Type.FLUSH:
			return 5
		Type.STRAIGHT:
			return 4
		Type.THREE_OF_A_KIND:
			return 3
		Type.PAIR:
			return 2
		Type.SINGLE:
			return 1
		_:
			return 0
