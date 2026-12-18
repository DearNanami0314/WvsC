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
const CardStatusInstanceScript := preload("res://Core/Cards/card_status_instance.gd")

## 卡牌状态（Array[CardStatusInstance]）
var statuses: Array = []

## 污染兼容属性：实际读写内置卡牌状态 `corrupted`
var corrupted: bool:
	get:
		return has_card_status("corrupted")
	set(value):
		if value:
			if not has_card_status("corrupted"):
				var registry = _get_card_status_registry()
				if registry == null:
					return
				var data = registry.get_entry("corrupted")
				if data is CardStatusData:
					var inst = CardStatusInstanceScript.new()
					inst.data = data
					inst.duration = CardTransformScript.duration_from_string(data.duration_default)
					inst.source = "corrupted"
					statuses.append(inst)
					Events.card_status_changed.emit(self, inst)
		else:
			remove_card_status("corrupted")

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


static var _next_instance_seq: int = 0

static func _gen_instance_id() -> String:
	_next_instance_seq += 1
	return "ci_" + str(Time.get_ticks_msec()) + "_" + str(_next_instance_seq)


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
# 卡牌状态 (Demo 1.8-P2)
# =========================================================

func has_card_status(status_id: String) -> bool:
	for st in statuses:
		if st != null and st.data != null and st.data.id == status_id:
			return true
	return false


func get_card_status(status_id: String):
	for st in statuses:
		if st != null and st.data != null and st.data.id == status_id:
			return st
	return null


## 施加/刷新一个状态实例（Refresh 刷新时长，Stack 叠层）
func apply_card_status(inst) -> void:
	if inst == null or inst.data == null:
		return
	var existing = get_card_status(inst.data.id)
	if existing != null:
		if inst.data.stack_behavior == CardStatusData.StackBehavior.Stack:
			existing.stacks = mini(existing.stacks + inst.stacks, maxi(inst.data.max_stacks, 1))
		existing.duration = inst.duration
		existing.source = inst.source
		Events.card_status_changed.emit(self, existing)
		return
	inst.stacks = clampi(inst.stacks, 1, maxi(inst.data.max_stacks, 1))
	statuses.append(inst)
	Events.card_status_changed.emit(self, inst)


func remove_card_status(status_id: String) -> bool:
	for i in range(statuses.size() - 1, -1, -1):
		var st = statuses[i]
		if st != null and st.data != null and st.data.id == status_id:
			statuses.remove_at(i)
			Events.card_status_changed.emit(self, null)
			return true
	return false


func expire_card_status_duration(duration: int) -> bool:
	var kept: Array = []
	var changed := false
	for st in statuses:
		if st != null and st.duration == duration:
			changed = true
		else:
			kept.append(st)
	if not changed:
		return false
	statuses.clear()
	statuses.append_array(kept)
	Events.card_status_changed.emit(self, null)
	return true


## 牌型辨识时是否应视为不存在
func is_play_blocked() -> bool:
	for st in statuses:
		if st != null and st.data != null and st.data.play_blocked:
			return true
	return false


func get_status_labels() -> Array:
	var out: Array = []
	for st in statuses:
		if st == null or st.data == null:
			continue
		var text := str(st.data.status_name)
		if st.stacks > 1:
			text += "×%d" % st.stacks
		out.append(text)
	return out


func get_status_tooltip() -> String:
	var parts: Array = []
	for st in statuses:
		if st == null or st.data == null:
			continue
		parts.append("%s：%s" % [st.data.status_name, st.data.description])
	return "\n".join(parts)


func serialize_statuses() -> Array:
	var out: Array = []
	for st in statuses:
		if st != null:
			out.append(st.to_dict())
	return out


func deserialize_statuses(raw: Array) -> void:
	statuses.clear()
	for item in raw:
		var inst = CardStatusInstanceScript.from_dict(item)
		if inst != null:
			statuses.append(inst)


## 延迟加载注册表：首次导入时注册表可能还没生成
static func _get_card_status_registry():
	var path := "res://Generated/card_status_registry.gd"
	return load(path) if ResourceLoader.exists(path) else null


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
