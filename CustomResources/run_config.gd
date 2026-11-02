class_name RunConfig
extends Resource

# =========================================================
# 周目配置 (Demo 1.0 / Demo 1.1 塔罗扩展)
# 职责：定义一个完整周目的配置——角色 + 多关塔罗牌组
#   - 数据驱动：不同周目只需创建不同 .tres
#   - 由 RunManager.start_new_run(run_config) 加载
#   - v1: nodes 数组持有所有 ExploreNodeBase 子类实例 (扁平节点图)
#   - v2 (Demo 1.1): stages 持有 Array[TarotDeck], 引入多关塔罗架构
#     详见 开发文档/塔罗牌驱动的探索推进-设计方案.md §4.2.1
#   - nodes 字段标记为 DEPRECATED, 运行时不查询 (D9)
# =========================================================

# -------------------------
# 元信息
# -------------------------
## 周目唯一ID
@export var run_id: String = ""
## 周目显示名（如"荒芜村庄调查"）
@export var display_name: String = ""

# -------------------------
# 角色
# -------------------------
## 角色原型数据（如 merlin.tres）
@export var character_data: CharacterData = null

# -------------------------
# 节点序列 (v1 — DEPRECATED, P2/P3 阶段移除)
# -------------------------
## 周目起始节点ID
@export var start_node_id: String = ""
## 所有节点（v1 扁平节点图；v2 起标记为 DEPRECATED, 运行时不查询）
@export var nodes: Array[ExploreNodeBase] = []

# -------------------------
# 多关塔罗牌组 (v2 Demo 1.1 新增)
# -------------------------
## 多关塔罗牌组(替代 nodes 字段); P2/P3 阶段流程引擎使用
@export var stages: Array[TarotDeck] = []
## 起始关 id (空=用 stages[0])
@export var start_stage_id: String = ""

# -------------------------
# 周目级特殊塔罗牌池 (v2 Demo 1.1 新增, Q-D 决策: 跨关共享, 移除式)
# -------------------------
## 周目级共享特殊塔罗牌池, insert_card 操控效果按 id 查 + 移除
@export var special_tarot_pool: Array[TarotCard] = []

# -------------------------
# 周目参数
# -------------------------
## 初始金币（覆盖角色数据中的 base_gold）
@export var starting_gold: int = 0
## 牌库上限
@export var max_deck_size: int = 108
## 随机种子：0 = 每局随机（默认）；非 0 = 固定种子（调试/复现用）
@export var run_seed: int = 0
## 种子原始文本（玩家输入，用于查看/复制；空=随机）
@export var run_seed_text: String = ""


# =========================================================
# 运行时辅助方法
# =========================================================

## 按 ID 查找节点
## v2 主路径: 遍历 stages → TarotCard.node_pool
## v1 fallback: 扁平 nodes 数组(若 stages 路径找不到, 用 nodes)
## D9 修订: nodes 字段 DEPRECATED, 但运行时仍允许 fallback 以兼容旧 demo
func get_node_by_id(node_id: String) -> ExploreNodeBase:
	if node_id.is_empty():
		return null
	# v2: 先查 stages
	if not stages.is_empty():
		var found: ExploreNodeBase = _find_node_in_stages(node_id)
		if found != null:
			return found
	# v1 fallback: 扁平 nodes 数组
	for node in nodes:
		if node != null and node.id == node_id:
			return node
	return null


## 在所有 stage 的所有 card.node_pool 中按 id 查节点
func _find_node_in_stages(node_id: String) -> ExploreNodeBase:
	for deck in stages:
		if deck == null:
			continue
		for card in deck.cards:
			if card == null:
				continue
			for n in card.node_pool:
				if n != null and n.id == node_id:
					return n
		for hidden in deck.hidden_cards:
			if hidden == null:
				continue
			for n in hidden.node_pool:
				if n != null and n.id == node_id:
					return n
	# 周目级特殊牌池
	for card in special_tarot_pool:
		if card == null:
			continue
		for n in card.node_pool:
			if n != null and n.id == node_id:
				return n
	return null


## 按 id 查 stage
func get_stage_by_id(stage_id: String) -> TarotDeck:
	for s in stages:
		if s != null and s.deck_id == stage_id:
			return s
	push_error("[RunConfig] 未找到 stage: %s" % stage_id)
	return null


## 获取起始 stage (start_stage_id 优先, 否则 stages[0])
func get_start_stage() -> TarotDeck:
	if not start_stage_id.is_empty():
		var s := get_stage_by_id(start_stage_id)
		if s != null:
			return s
	return stages[0] if not stages.is_empty() else null


## 在所有 stage/hidden_cards/special_tarot_pool 范围找 TarotCard
func find_tarot_card_anywhere(card_id: String) -> TarotCard:
	for s in stages:
		if s == null:
			continue
		var c: TarotCard = s.get_card_by_id(card_id)
		if c != null:
			return c
	for c in special_tarot_pool:
		if c != null and c.card_id == card_id:
			return c
	return null


## 节点总数 (v2: stages 内节点 + nodes)
func get_node_count() -> int:
	var count := 0
	for deck in stages:
		if deck == null:
			continue
		for card in deck.cards:
			if card != null:
				count += card.node_pool.size()
		for hidden in deck.hidden_cards:
			if hidden != null:
				count += hidden.node_pool.size()
	for card in special_tarot_pool:
		if card != null:
			count += card.node_pool.size()
	count += nodes.size()
	return count
