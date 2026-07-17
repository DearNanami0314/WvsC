class_name CharacterStats
extends RefCounted

# =========================================================
# 角色运行时状态 (Demo 1.0 前置)
# 职责：贯穿整局游戏的角色数据载体，跨战斗持久
#   - 牌堆三件套（就绪/弃牌/销毁），篝火可重置
#   - 技能列表（可替换/获得）
#   - 基础属性 + 修正器（遗物/事件增量修改）
#   - 角色标记（剧情/战斗分支控制）
#   - 金币/遗物/统计
#
# 与 CharacterData 的关系：
#   CharacterData (.tres) = 角色原型（静态配置）
#   CharacterStats (运行时) = 角色当前状态（从原型初始化，之后可变）
# =========================================================

# -------------------------
# 身份
# -------------------------
## 角色ID（对应 CharacterData.id）
var character_id: String = ""
## 显示名
var display_name: String = ""

# -------------------------
# 关卡进度
# -------------------------
## 当前关卡序号（从0开始，每过一个节点+1）
var stage_index: int = 0
## 周目轮次（每次开始新周目+1，统计用）
var loop_count: int = 0

# -------------------------
# 生命
# -------------------------
## 最大生命值（可被遗物/升级修改）
var max_hp: int = 60
## 当前生命值（跨战斗携带，篝火可恢复）
var current_hp: int = 60

# -------------------------
# 牌堆三件套（CardInstance 列表）
# -------------------------
## 就绪牌堆（抽牌来源）
var draw_pile: Array = []
## 弃牌堆（打出的牌进入此处，治疗时回就绪牌堆）
var discard_pile: Array = []
## 销毁牌堆（永久移除的牌）
var destroyed_pile: Array = []

# -------------------------
# 技能
# -------------------------
## 角色当前技能列表（可替换/获得）
var skills: Array[Skill] = []

# -------------------------
# 大小王（独立系统，不加入牌组）
# -------------------------
## 大王（CardData 引用，左下角图标显示）
var big_joker: CardData = null
## 小王（CardData 引用，左下角图标显示）
var little_joker: CardData = null
## 大王是否已使用（本场战斗）
var big_joker_used: bool = false
## 小王是否已使用（本场战斗）
var little_joker_used: bool = false

# -------------------------
# 全局加成（牌库中有特定牌时生效，进出牌堆时增减）
# -------------------------
## 额外伤害加成（♠J 持有时 +1）
var bonus_damage: int = 0
## 额外治疗加成（♥J 持有时 +1）
var bonus_heal: int = 0

# -------------------------
# 基础属性（base 值 + modifiers 修正）
# -------------------------
## 基础每回合抽牌数
var base_cards_per_turn: int = 5
## 基础手牌上限
var base_max_hand_size: int = 8

## 属性修正器：key(属性名) → 增量值
## 常用 key: "cards_per_turn", "max_hand_size", "damage_multiplier", "heal_multiplier"
var modifiers: Dictionary = {}

# -------------------------
# 经济 & 遗物
# -------------------------
## 金币（商店购买用）
var gold: int = 0
## 已获得的遗物列表
var relics: Array = []

# -------------------------
# 角色标记
# -------------------------
## 剧情标记 / 战斗分支标记（如 "met_npc_alex", "chose_dark_path"）
var flags: Array[String] = []

# -------------------------
# 本局统计
# -------------------------
## 统计数据：key → 累计值
## 常用 key: "battles_won", "battles_fought", "total_damage_dealt", "total_damage_taken", "cards_destroyed"
var statistics: Dictionary = {}


# =========================================================
# 初始化
# =========================================================

## 从 CharacterData 原型初始化（新游戏开始时调用）
func init_from_data(data: CharacterData) -> void:
	if data == null:
		push_error("[CharacterStats] init_from_data: data 为空")
		return
	character_id = data.id
	display_name = data.display_name
	max_hp = data.base_hp
	current_hp = data.base_hp

	# 战斗参数（从角色数据读取，替代硬编码默认值）
	base_cards_per_turn = data.base_cards_per_turn
	base_max_hand_size = data.base_max_hand_size
	gold = data.base_gold

	# 技能列表（拷贝，避免改原型）
	skills = data.exclusive_skills.duplicate()

	# 大小王引用（不加入牌组，独立系统）
	big_joker = data.big_joker
	little_joker = data.little_joker
	big_joker_used = false
	little_joker_used = false

	# 构建初始牌组（不含大小王）
	draw_pile = DeckFactory.build_character_deck(data)
	discard_pile.clear()
	destroyed_pile.clear()

	Log.d("[CharacterStats] 初始化完成: %s (HP=%d, 牌堆=%d, 技能=%d, 抽牌=%d, 手牌上限=%d, 大王=%s, 小王=%s)" % [
		display_name, max_hp, draw_pile.size(), skills.size(), base_cards_per_turn, base_max_hand_size,
		"有" if big_joker else "无", "有" if little_joker else "无"
	])


## 从存档恢复（Demo 1.0 存档系统接入时用）
func load_from_save(save_data: Dictionary) -> void:
	character_id = save_data.get("character_id", "")
	display_name = save_data.get("display_name", "")
	max_hp = save_data.get("max_hp", 60)
	current_hp = save_data.get("current_hp", 60)
	# 牌堆(draw_pile/discard_pile/destroyed_pile)含 CardInstance(Resource)
	# JSON 无法序列化，读档时 init_from_data 已重建牌堆，跳过 JSON 数据
	base_cards_per_turn = save_data.get("base_cards_per_turn", 5)
	base_max_hand_size = save_data.get("base_max_hand_size", 8)
	modifiers = save_data.get("modifiers", {})
	gold = save_data.get("gold", 0)
	relics = save_data.get("relics", [])
	statistics = save_data.get("statistics", {})
	stage_index = save_data.get("stage_index", 0)
	loop_count = save_data.get("loop_count", 0)
	# 牌堆(draw_pile/discard_pile/destroyed_pile)含 CardInstance(Resource引用)
	# JSON 无法序列化，读档时 init_from_data 已重建牌堆，跳过 JSON 数据
	# skills 同理（Resource 引用），init_from_data 已重置
	# flags 需要 Array[String]
	flags.clear()
	for f in save_data.get("flags", []):
		flags.append(str(f))


## 导出存档数据
func export_save() -> Dictionary:
	return {
		"character_id": character_id,
		"display_name": display_name,
		"max_hp": max_hp,
		"current_hp": current_hp,
		"draw_pile": draw_pile,
		"discard_pile": discard_pile,
		"destroyed_pile": destroyed_pile,
		"skills": skills,
		"base_cards_per_turn": base_cards_per_turn,
		"base_max_hand_size": base_max_hand_size,
		"modifiers": modifiers,
		"gold": gold,
		"relics": relics,
		"flags": flags,
		"statistics": statistics,
		"stage_index": stage_index,
		"loop_count": loop_count,
	}


# =========================================================
# 属性获取（base + 修正器）
# =========================================================

## 每回合抽牌数 = base + 修正
func get_cards_per_turn() -> int:
	return base_cards_per_turn + int(modifiers.get("cards_per_turn", 0))

## 手牌上限 = base + 修正
func get_max_hand_size() -> int:
	return base_max_hand_size + int(modifiers.get("max_hand_size", 0))

## 伤害乘数（1.0 = 无修正，1.5 = +50% 伤害）
func get_damage_multiplier() -> float:
	return 1.0 + float(modifiers.get("damage_multiplier", 0.0))

## 治疗乘数
func get_heal_multiplier() -> float:
	return 1.0 + float(modifiers.get("heal_multiplier", 0.0))

## 获取任意属性修正值
func get_modifier(key: String) -> float:
	return float(modifiers.get(key, 0.0))


# =========================================================
# 修正器管理
# =========================================================

## 添加属性修正（遗物获得/事件触发时调用）
func add_modifier(key: String, value: float) -> void:
	modifiers[key] = get_modifier(key) + value
	Log.d("[CharacterStats] 修正器更新: %s += %.1f → 当前=%.1f" % [key, value, get_modifier(key)])

## 移除属性修正（遗物丢失时调用）
func remove_modifier(key: String, value: float) -> void:
	modifiers[key] = get_modifier(key) - value
	Log.d("[CharacterStats] 修正器移除: %s -= %.1f → 当前=%.1f" % [key, value, get_modifier(key)])


# =========================================================
# 技能管理
# =========================================================

## 替换技能（升级/事件选择时调用）
func replace_skill(old_skill: Skill, new_skill: Skill) -> void:
	var idx := skills.find(old_skill)
	if idx >= 0:
		skills[idx] = new_skill
		Log.d("[CharacterStats] 技能替换: index=%d, %s → %s" % [idx, old_skill.skill_name, new_skill.skill_name])
	else:
		push_warning("[CharacterStats] replace_skill: 未找到技能 %s" % old_skill.skill_name)

## 获得新技能
func add_skill(new_skill: Skill) -> void:
	skills.append(new_skill)
	Log.d("[CharacterStats] 获得技能: %s" % new_skill.skill_name)

## 移除技能
func remove_skill(skill: Skill) -> void:
	skills.erase(skill)
	Log.d("[CharacterStats] 移除技能: %s" % skill.skill_name)


# =========================================================
# 牌堆管理
# =========================================================

## 牌堆总数
func get_total_cards() -> int:
	return draw_pile.size() + discard_pile.size() + destroyed_pile.size()

## 向就绪牌堆添加一张牌（获得新牌时调用）
func add_card_to_draw_pile(card: CardInstance) -> void:
	draw_pile.append(card)
	Log.d("[CharacterStats] 就绪牌堆 +1, 总数=%d" % draw_pile.size())

## 永久销毁一张牌
func destroy_card(card) -> void:
	draw_pile.erase(card)
	discard_pile.erase(card)
	destroyed_pile.append(card)
	Log.d("[CharacterStats] 卡牌已销毁: %s" % card.id)

## 篝火休整：弃牌堆 → 就绪牌堆，洗牌
func rest_at_bonfire() -> void:
	while not discard_pile.is_empty():
		draw_pile.append(discard_pile.pop_front())
	draw_pile.shuffle()
	Log.d("[CharacterStats] 篝火休整: 就绪牌堆=%d, 弃牌堆=%d" % [draw_pile.size(), discard_pile.size()])


# =========================================================
# 生命管理
# =========================================================

## 受伤（跨战斗层面，非战斗内结算）
func take_damage_outside_combat(amount: int) -> void:
	current_hp = maxi(current_hp - amount, 0)
	Log.d("[CharacterStats] 角色受伤: -%d HP (当前=%d/%d)" % [amount, current_hp, max_hp])

## 治疗（跨战斗层面，篝火/事件）
func heal_outside_combat(amount: int) -> void:
	current_hp = mini(current_hp + amount, max_hp)
	Log.d("[CharacterStats] 角色治疗: +%d HP (当前=%d/%d)" % [amount, current_hp, max_hp])

## 增加最大生命值（升级/遗物）
func increase_max_hp(amount: int) -> void:
	max_hp += amount
	current_hp += amount  # 增加上限时也回满等量
	Log.d("[CharacterStats] 最大生命增加: +%d (当前=%d/%d)" % [amount, current_hp, max_hp])

## 是否死亡
func is_dead() -> bool:
	return current_hp <= 0


# =========================================================
# 经济
# =========================================================

## 获得金币
func add_gold(amount: int) -> void:
	gold += amount
	Log.d("[CharacterStats] 金币 +%d (当前=%d)" % [amount, gold])

## 花费金币（返回是否成功）
func spend_gold(amount: int) -> bool:
	if gold < amount:
		return false
	gold -= amount
	Log.d("[CharacterStats] 金币 -%d (当前=%d)" % [amount, gold])
	return true


# =========================================================
# 遗物
# =========================================================

## 获得遗物
func add_relic(relic) -> void:
	relics.append(relic)
	Log.d("[CharacterStats] 获得遗物: %s (总计=%d)" % [relic.get("id") if relic else "?", relics.size()])

## 检查是否拥有某遗物
func has_relic(relic_id: String) -> bool:
	for r in relics:
		if r and r.get("id") == relic_id:
			return true
	return false


# =========================================================
# 标记管理
# =========================================================

## 添加标记
func add_flag(flag: String) -> void:
	if not flags.has(flag):
		flags.append(flag)
		Log.d("[CharacterStats] 添加标记: %s" % flag)

## 检查标记
func has_flag(flag: String) -> bool:
	return flags.has(flag)

## 移除标记
func remove_flag(flag: String) -> void:
	flags.erase(flag)


# =========================================================
# 统计
# =========================================================

## 累加统计值
func add_stat(key: String, amount: int = 1) -> void:
	statistics[key] = int(statistics.get(key, 0)) + amount

## 获取统计值
func get_stat(key: String) -> int:
	return int(statistics.get(key, 0))


# =========================================================
# 战斗结束同步
# =========================================================

## 战斗结束后，将战斗内的牌堆状态同步回角色
## draw_pile / discard_pile / destroyed_pile 从 DeckManager 拉取
func sync_after_battle(deck_manager: DeckManager) -> void:
	if deck_manager == null:
		return
	draw_pile = deck_manager.draw_pile.duplicate()
	discard_pile = deck_manager.discard_pile.duplicate()
	# 销毁堆：如果 DeckManager 有 destroyed_pile 就拉取
	if deck_manager.has_method("get_destroyed_pile"):
		destroyed_pile = deck_manager.get_destroyed_pile().duplicate()
	elif deck_manager.get("destroyed_pile") != null:
		destroyed_pile = deck_manager.destroyed_pile.duplicate()

	# 统计：战斗中销毁的牌
	var destroyed_in_battle := destroyed_pile.size()
	if destroyed_in_battle > 0:
		add_stat("cards_destroyed", destroyed_in_battle)

	Log.d("[CharacterStats] 战斗后同步: 就绪=%d, 弃牌=%d, 销毁=%d" % [
		draw_pile.size(), discard_pile.size(), destroyed_pile.size()
	])
