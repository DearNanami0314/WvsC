class_name MonsterDeck
extends RefCounted

const CardTransformScript := preload("res://Core/Cards/card_transform.gd")
const CardTransformServiceScript := preload("res://Core/Cards/card_transform_service.gd")

# =========================================================
# 怪物牌堆 (Demo 1.4 怪物牌型机制)
# 职责：每个敌人独立使用一副牌堆
#   - standard: 52 张（A-K × 4 花色，无大小王）
#   - even:     24 张（2/4/6/8/10/Q × 4 花色），供「连结」词条使用
#   - draw(count): 抽 count 张；不足时把已打出的牌洗回补足
#   - discard(cards): 打出的牌进入弃牌堆
# 由 BattleController 为每个 EnemyController 创建并注入
# =========================================================

const MODE_STANDARD := "standard"
const MODE_EVEN := "even"

var draw_pile: Array = []
var discard_pile: Array = []
var mode := MODE_STANDARD


func _init(p_mode: String = MODE_STANDARD) -> void:
	mode = p_mode
	build_full_deck()


## 构建并洗牌；不传 mode 时沿用当前模式
func build_full_deck(p_mode: String = "") -> void:
	if not p_mode.is_empty():
		mode = p_mode
	draw_pile = (
		DeckFactory.build_even_poker_deck()
		if mode == MODE_EVEN
		else DeckFactory.build_full_poker_deck()
	)
	RunManager.shuffle_array(draw_pile)
	discard_pile.clear()
	Log.d("[MonsterDeck] 构建: %d 张 (%s)" % [draw_pile.size(), mode])


## 抽牌（不足则洗回已打出的牌）
func draw(count: int) -> Array:
	var result: Array = []
	for _i in range(count):
		if draw_pile.is_empty():
			_reshuffle_discard()
		if draw_pile.is_empty():
			break
		result.append(draw_pile.pop_back())
	return result


## 打出牌进入弃牌堆
## 敌方牌同样遵守“进入弃牌堆 → until_discard 变牌过期”
func discard(cards: Array) -> void:
	for c in cards:
		if c == null:
			continue
		if c is CardInstance:
			CardTransformServiceScript.expire_card(
				c, CardTransformScript.Duration.UNTIL_DISCARD, false
			)
		discard_pile.append(c)


func get_draw_count() -> int:
	return draw_pile.size()


func get_discard_count() -> int:
	return discard_pile.size()


# =========================================================
# 内部
# =========================================================

func _reshuffle_discard() -> void:
	if discard_pile.is_empty():
		return
	draw_pile.append_array(discard_pile)
	discard_pile.clear()
	RunManager.shuffle_array(draw_pile)
	Log.d("[MonsterDeck] 牌堆抽空，洗回已打出牌: 现在 %d 张" % draw_pile.size())
