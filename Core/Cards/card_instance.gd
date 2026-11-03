class_name CardInstance
extends CardData

# =========================================================
# 卡牌实例 (Demo 0.95 → 1.7.2 变牌)
# 职责：运行时卡牌实例，继承 CardData 的全部只读属性
#        额外携带运行时状态（腐蚀、变形等）
# 设计：
#   - 继承而非包裹：card is CardData 在全部消费侧代码中通过
#   - 隔离 .tres 共享引用：两张 ♠K 分别实例化，互不影响
#   - base_card + transforms：记录原始模板与变化，支持叠加/过期/存档
# =========================================================

const CardTransformScript := preload("res://Core/Cards/card_transform.gd")

## 腐蚀标记 — 被腐蚀的牌不可用于组建牌型
var corrupted: bool = false

## 唯一实例ID — 用于 UI 选中区分同 id 的不同实例
var instance_id: String = ""

## 原始模板（变牌后仍保留，用于重算/存档）
var base_card: CardData = null

## 变化列表（按施加顺序；BECOME 会清空之前的变化）
var transforms: Array = []


## 从 CardData 模板复制字段创建实例
static func from_template(data: CardData) -> CardInstance:
	if data == null:
		push_error("[CardInstance] from_template 收到 null data")
		return null
	var inst = CardInstance.new()
	inst.base_card = data
	inst._copy_identity(data)
	inst.transforms = []
	# 生成唯一实例ID
	inst.instance_id = inst._gen_instance_id()
	return inst


static func _gen_instance_id() -> String:
	return "ci_" + str(Time.get_ticks_msec()) + "_" + str(randi() % 100000)


# =========================================================
# 变牌
# =========================================================

## 施加一条变化并重算
## BECOME_CARD：按设计清空之前的变化，整张牌以目标为准
func apply_transform(t) -> void:
	if t == null:
		return
	ensure_base_card()
	if t.kind == CardTransformScript.Kind.BECOME_CARD:
		transforms.clear()
	transforms.append(t)
	recompute()


## 移除指定持续时间的变化；返回是否有变化被移除
func expire_duration(duration: int) -> bool:
	if transforms.is_empty():
		return false
	var before := transforms.size()
	var kept: Array = []
	for t in transforms:
		if t.duration != duration:
			kept.append(t)
	if kept.size() == before:
		return false
	transforms = kept
	recompute()
	return true


## 从 base_card 重新计算当前身份
func recompute() -> void:
	if base_card == null:
		return
	_copy_identity(base_card)
	for t in transforms:
		match t.kind:
			CardTransformScript.Kind.SET_RANK:
				rank = _wrap_rank(int(t.value))
			CardTransformScript.Kind.SET_SUIT:
				suit = int(t.value)
			CardTransformScript.Kind.RANK_DELTA:
				rank = _wrap_rank(rank + int(t.value))
			CardTransformScript.Kind.BECOME_CARD:
				if t.target_card != null:
					_copy_identity(t.target_card)
	_refresh_display_name()


func is_transformed() -> bool:
	return not transforms.is_empty()


func get_base_id() -> String:
	return base_card.id if base_card != null else id


# =========================================================
# 内部
# =========================================================

## 没有 base_card 的实例（测试/直接 new）先给当前状态拍快照
func ensure_base_card() -> void:
	if base_card != null:
		return
	var snap := CardData.new()
	snap.id = id
	snap.suit = suit
	snap.rank = rank
	snap.cost = cost
	snap.card_type = card_type
	snap.display_name = display_name
	snap.description = description
	snap.art = art
	snap.tags = tags.duplicate() if tags != null else PackedStringArray()
	snap.special_skill_id = special_skill_id
	snap.rarity = rarity
	snap.special = special
	base_card = snap


func _copy_identity(src: CardData) -> void:
	id = src.id
	suit = src.suit
	rank = src.rank
	cost = src.cost
	card_type = src.card_type
	display_name = src.display_name
	description = src.description
	art = src.art
	tags = src.tags.duplicate() if src.tags != null else PackedStringArray()
	special_skill_id = src.special_skill_id
	rarity = src.rarity
	special = src.special


## 点数循环：1..13（A..K）
func _wrap_rank(r: int) -> int:
	return posmod(r - 1, 13) + 1


## 普通牌的显示名跟着花色/点数走；特殊牌保留能力名
func _refresh_display_name() -> void:
	var base_short := base_card.get_short_text() if base_card != null else ""
	var cur_short := get_short_text()
	if display_name.is_empty() or display_name == base_short or display_name == cur_short:
		display_name = cur_short
