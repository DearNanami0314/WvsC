class_name TarotDeck
extends Resource

# =========================================================
# 关卡塔罗牌组 (Demo 1.1)
# 职责：定义一关的全部塔罗牌 + 顺序约束 + 隐藏牌池
#   - 一关 = 一副 TarotDeck; 每关首张 is_stage_start, 末张 is_stage_end 牌
#   - 运行时由 TarotState.start_stage() 洗牌后初始化 deck_pending
#   - hidden_cards 不参与初始洗牌, 可被 insert_card 操控效果动态插入
#   - order_constraints 在洗牌时保持 before 在 after 之前
#   - stage_complete_effect 在关末自动执行（如恢复 HP）
#
# 数据驱动：每关独立 .tres, 在编辑器中配置
# 详见：开发文档/塔罗牌驱动的探索推进-设计方案.md §4.1.2
# =========================================================

# -------------------------
# 身份
# -------------------------
## 关卡唯一 id（如 "demo_stage1"）
@export var deck_id: String = ""

## 关卡显示名（如"荒芜村庄入口"）
@export var display_name: String = ""

## 关卡描述（UI 副标题/提示用）
@export_multiline var description: String = ""


# -------------------------
# 牌池（初洗前的固定顺序）
# -------------------------
## 所有候选塔罗牌（未洗前固定顺序）
## 顺序约定：数组开头到底 = 牌堆底到顶（运行时 pop_back 弹顶）
## 第一张必须含 is_stage_start=true；末张必须含 is_stage_end=true
## 未设置 is_stage_start/end 的牌会被随机洗到中间（仅受 order_constraints 约束）
@export var cards: Array[TarotCard] = []


# -------------------------
# 隐藏牌池（本关内可被 insert_card 动态插入的额外牌）
# -------------------------
## 不参与初始洗牌, 可被 insert_card 操控效果按 id 找到后插入 deck_pending
## 被插入后从 hidden_cards 移除（本关内一次性使用）
## 若需跨关共享的特殊牌,放在 RunConfig.special_tarot_pool, 不放这里
@export var hidden_cards: Array[TarotCard] = []


## 运行时：已被 insert_card / random_encounter 取走、但后续仍需按 id 查回的隐藏牌
## （取走后从 hidden_cards 移除以防重复插入，但玩家仍可能在候选/路径里看到它）
var _removed_hidden: Array[TarotCard] = []


# -------------------------
# 顺序锚点（洗牌时的硬约束）
# -------------------------
## 形式: [{ "before": card_id_a, "after": card_id_b }, ...]
## 洗牌时保证 before 在 after 之前（即 before 先翻开）
## 仅涉及 middle_pool（非首尾牌）的约束有效；涉首尾牌的约束会被忽略 + 警告
## 设计文档 §6.1: Fisher-Yates + 拒绝采样 100 次, 不通过退化用原顺序
@export var order_constraints: Array[Dictionary] = []


# -------------------------
# 关末结算
# -------------------------
## 关末自动执行的 StatEffect（如恢复一定 HP、清当前关 buff）
## 在 $stage_end 触发 TarotState.start_stage(下一关) 之前应用
@export var stage_complete_effect: StatEffect = null


# =========================================================
# 公开接口
# =========================================================

## 在 cards + hidden_cards + 已取走的隐藏牌 中按 id 查 TarotCard
func get_card_by_id(card_id: String) -> TarotCard:
	if card_id.is_empty():
		return null
	for c in cards:
		if c != null and c.card_id == card_id:
			return c
	for c in hidden_cards:
		if c != null and c.card_id == card_id:
			return c
	for c in _removed_hidden:
		if c != null and c.card_id == card_id:
			return c
	return null


## 在 hidden_cards 中按 id 查（用于 insert_card 操控效果查找）
func get_hidden_card_by_id(card_id: String) -> TarotCard:
	if card_id.is_empty():
		return null
	for c in hidden_cards:
		if c != null and c.card_id == card_id:
			return c
	return null


## 从 hidden_cards 移除一张牌（被 insert_card 取走后调用）
## 取走的牌进入 _removed_hidden 缓存，仍可按 id 查回（用于候选/路径显示）
func remove_hidden_card(card_id: String) -> void:
	for i in range(hidden_cards.size()):
		if hidden_cards[i] != null and hidden_cards[i].card_id == card_id:
			_removed_hidden.append(hidden_cards[i])
			hidden_cards.remove_at(i)
			return


## 本关总候选牌数（不含 hidden）
func get_card_count() -> int:
	return cards.size()


## 验证本 deck 配置完整性（编辑器/测试用）
## 返回错误字符串列表，空数组=OK
func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	var start_count := 0
	var end_count := 0
	for c in cards:
		if c == null:
			errors.append("cards 数组中含 null 元素")
			continue
		if c.card_id.is_empty():
			errors.append("存在 card_id 为空的 TarotCard")
		if c.is_stage_start:
			start_count += 1
		if c.is_stage_end:
			end_count += 1
	if start_count == 0:
		errors.append("无 is_stage_start 牌（关首张必须标记）")
	elif start_count > 1:
		errors.append("多张 is_stage_start 牌（只能有 1 张关首）")
	if end_count == 0:
		errors.append("无 is_stage_end 牌（关末张必须标记）")
	elif end_count > 1:
		errors.append("多张 is_stage_end 牌（只能有 1 张关末）")
	# 检查 order_constraints 涉及的 card_id 是否在 cards 内
	for c in order_constraints:
		var before_id: String = str(c.get("before", ""))
		var after_id: String = str(c.get("after", ""))
		if before_id.is_empty() or after_id.is_empty():
			errors.append("order_constraints 项缺 before/after 字段")
			continue
		if get_card_by_id(before_id) == null:
			errors.append("order_constraints.before 引用不存在: %s" % before_id)
		if get_card_by_id(after_id) == null:
			errors.append("order_constraints.after 引用不存在: %s" % after_id)
	return errors


## 是否是有效配置
func is_valid() -> bool:
	return validate().is_empty()