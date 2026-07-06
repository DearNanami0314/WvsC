class_name CardInstance
extends CardData

# =========================================================
# 卡牌实例 (Demo 0.95)
# 职责：运行时卡牌实例，继承 CardData 的全部只读属性
#        额外携带运行时状态（腐蚀、标记等）
# 设计理由：
#   - 继承而非包裹：card is CardData 在全部消费侧代码中通过
#   - 隔离 .tres 共享引用：两张 ♠K 分别实例化，互不影响
#   - 扩展性：后续可加 destroyed、copied、locked 等状态字段
# =========================================================

## 腐蚀标记 — 被腐蚀的牌不可用于组建牌型
var corrupted: bool = false

## 唯一实例ID — 用于 UI 选中区分同 id 的不同实例
var instance_id: String = ""

## 其他运行时状态（后续扩展）
# var destroyed: bool = false
# var locked: bool = false


## 从 CardData 模板复制字段创建实例（深拷贝数值字段，不共享 Resource）
static func from_template(data: CardData) -> CardInstance:
	if data == null:
		push_error("[CardInstance] from_template 收到 null data")
		return null
	var inst = CardInstance.new()
	inst.id = data.id
	inst.suit = data.suit
	inst.rank = data.rank
	inst.cost = data.cost
	inst.card_type = data.card_type
	inst.display_name = data.display_name
	inst.description = data.description
	# tags 安全复制
	if data.tags != null:
		inst.tags = data.tags.duplicate()
	else:
		inst.tags = PackedStringArray()
	inst.special_skill_id = data.special_skill_id
	inst.special = data.special   # CardSpecialData 和 EffectSequence 是只读的，共享安全
	# 生成唯一实例ID
	inst.instance_id = inst._gen_instance_id()
	return inst


static func _gen_instance_id() -> String:
	return "ci_" + str(Time.get_ticks_msec()) + "_" + str(randi() % 100000)
