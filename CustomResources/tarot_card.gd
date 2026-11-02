class_name TarotCard
extends Resource

# =========================================================
# 塔罗牌数据 (Demo 1.1)
# 职责：定义一张塔罗牌——关内流程单元,绑定一个入口节点 + 一组节点链
#   - 一副 TarotDeck 含若干 TarotCard; 每关首张 is_stage_start, 末张 is_stage_end
#   - 翻开后进入 entry_node_id 对应的节点; node_pool 持有本牌背后的全部节点实例
#   - 节点链组末用 next_node_id = "$tarot_reveal"/"$stage_end"/"$run_end" 串联回塔罗流程
#   - on_reveal_effect 在进入入口节点前对 CharacterStats 应用
#   - on_reveal_manipulations 在进入入口节点前压入 EffectStack 异步执行
#
# 数据驱动：每张塔罗牌都是独立 .tres, 可在编辑器中配置节点池与效果
# 详见：开发文档/塔罗牌驱动的探索推进-设计方案.md §4.1.1
#      开发文档/塔罗抽牌视图-设计方案.md §4.1（Demo 1.4 分类扩展）
# =========================================================

# -------------------------
# 类型（Demo 1.4）
# -------------------------
## 牌类型：NODE=选中后进入 entry_node_id 节点；EFFECT=选中后在本视图内直接结算效果
## 两者互斥：NODE 必须有 entry_node_id，EFFECT 必须有 tarot_effect
enum CardType { NODE, EFFECT }


# -------------------------
# 身份
# -------------------------
## 塔罗牌唯一 id（如 "stage1_magician", "special_hermit_shop"）
@export var card_id: String = ""

## 牌类型（默认 NODE，保持旧 .tres 兼容）
@export var card_type: CardType = CardType.NODE

## 效果牌配置（card_type=EFFECT 时使用）
@export var tarot_effect: TarotEffectConfig = null

## UI 显示名（如"魔术师"）
@export var display_name: String = ""

## 大阿尔卡那编号 0-21（对应 Art/Tarot/*.png 美术索引, -1=自定义非标准牌）
@export var major_arcana_index: int = -1

## 翻牌后面板上的描述文本
@export_multiline var description: String = ""


# -------------------------
# 视觉
# -------------------------
## 正面图（引用 Art/Tarot/*.png）
@export var art_texture: Texture2D = null

## 背面图（可空用默认背面）
@export var back_texture: Texture2D = null


# -------------------------
# 流程
# -------------------------
## 翻牌后跳转的第一个节点 id（必须在 node_pool 内）
@export var entry_node_id: String = ""

## 是否本关起始牌（进关自动翻第一张,每副 TarotDeck 仅 1 张）
@export var is_stage_start: bool = false

## 是否本关末张牌（翻完即关结束,每副 TarotDeck 仅 1 张）
@export var is_stage_end: bool = false

## 是否重要剧情牌（影响审判牌效果：重洗时只选非剧情牌；
## 命运之轮三选一时若含剧情牌则只能选剧情牌）
@export var is_story: bool = false


# -------------------------
# 标签（用于 5 种操控效果筛选）
# -------------------------
## 常用标签: "narrative" / "choice" / "battle" / "shop" / "elite" / "boss" / "event" / "tutorial"
@export var tags: PackedStringArray = PackedStringArray()


# -------------------------
# 翻开前效果（可选）
# -------------------------
## 翻牌时在进入入口节点前对 CharacterStats 应用的 StatEffect
## 典型用法：战斗牌进入时设临时 flag, 叙事牌进入时给金币等
@export var on_reveal_effect: StatEffect = null


# -------------------------
# 翻开时牌堆操控效果（可选）
# -------------------------
## 翻开此牌时立刻执行的塔罗操控 ConfiguredEffect 数组
## 例：隐士牌 = [insert_card(hermit_shop_card)]
## 例：命运之轮 = [delay_card(delay_by=2)]
## 操控效果继承 BaseEffect, 走 EffectStack 异步执行
@export var on_reveal_manipulations: Array[ConfiguredEffect] = []


# -------------------------
# 节点池（本牌对应的节点链所有节点实例）
# -------------------------
## 本牌的所有节点实例, entry_node_id 必须在本池内
## 节点间按 next_node_id 串联, 组末用 $tarot_reveal/$stage_end/$run_end 串回塔罗流程
## 让节点池自包含在 TarotCard 中, 便于 .tres 编辑器中编辑
@export var node_pool: Array[ExploreNodeBase] = []


# =========================================================
# 公开接口
# =========================================================

## 按 id 在本牌节点池中查找节点
func get_node_by_id(node_id: String) -> ExploreNodeBase:
	if node_id.is_empty():
		return null
	for n in node_pool:
		if n != null and n.id == node_id:
			return n
	return null


## 是否含某标签
func has_tag(tag: String) -> bool:
	return tag in tags


## 是否含任一标签
func has_any_tag(check_tags: PackedStringArray) -> bool:
	for t in check_tags:
		if t in tags:
			return true
	return false


## 简短描述（用于日志/UI 列表）
func get_short_label() -> String:
	return "%s(%s)" % [display_name, card_id]


## 是否有翻牌时效果（任一）
func has_reveal_effects() -> bool:
	return on_reveal_effect != null or not on_reveal_manipulations.is_empty()


# =========================================================
# 类型判定（Demo 1.4）
# =========================================================

## 是否为节点牌（选中后进入节点）
func is_node_card() -> bool:
	return card_type == CardType.NODE


## 是否为效果牌（选中后在本视图内结算效果）
func is_effect_card() -> bool:
	return card_type == CardType.EFFECT


## 是否配置完整（NODE 需 entry_node_id；EFFECT 需 tarot_effect）
func is_config_valid() -> bool:
	if card_type == CardType.NODE:
		return not entry_node_id.is_empty()
	return tarot_effect != null and tarot_effect.is_valid()