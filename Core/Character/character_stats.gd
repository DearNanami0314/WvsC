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

# 用 preload 显式引用以避免对全局 class_name 注册顺序的依赖
const _SkillLibrary := preload("res://Core/Skills/skill_registry.gd")
const _DeckFactory := preload("res://Deck/deck_factory.gd")
const _CardTransform := preload("res://Core/Cards/card_transform.gd")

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
## 角色当前技能列表（由 skill_slots 派生，供 UI 展示/存档）
var skills: Array[Skill] = []
## 槽位 → 技能（槽位名 = PatternTypes.Type / CardData.Suit 枚举名）
var skill_slots: Dictionary = {}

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
## 额外伤害加成（由牌库中的被动牌通过 passive_bonus 效果提供）
var bonus_damage: int = 0
## 额外治疗加成（由牌库中的被动牌通过 passive_bonus 效果提供）
var bonus_heal: int = 0
## 牌库提供的额外弃牌保留数（由 passive_bonus 效果重算，不存档）
var passive_discard_retain: int = 0

# -------------------------
# 基础属性（base 值 + modifiers 修正）
# -------------------------
## 基础每回合抽牌数
var base_cards_per_turn: int = 5
## 基础手牌上限
var base_max_hand_size: int = 8
## 基础弃牌保留数（回合结束弃牌时允许保留的牌数）
var base_discard_retain: int = 0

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
# 战斗 BUFF（持续 N 场）
# -------------------------
## [{id, remaining_battles, modifiers}]
var active_buffs: Array[Dictionary] = []

# -------------------------
# 随从
# -------------------------
## 已拥有的随从 id（默认上限 1）
var companions: Array[String] = []
## 当前出战随从 id（空 = 无）
var active_companion_id: String = ""
## 随从数量上限（默认 1，可由剧情/遗物调整）
var max_companions: int = 1

# -------------------------
# 角色标记
# -------------------------
## 剧情标记 / 战斗分支标记（name -> int）
var flags: Dictionary = {}

# -------------------------
# 本局统计
# -------------------------
## 统计数据：key → 累计值
## 常用 key: "battles_won", "battles_fought", "total_damage_dealt", "total_damage_taken", "cards_destroyed"
var statistics: Dictionary = {}

# -------------------------
# 持续性战斗前置状态
# -------------------------
## 每次战斗开始时自动施加的状态（跨战斗持久，由剧情/事件触发写入）
## 格式: [{"status_id": "divine_shield", "stacks": 1}, ...]
## 同一 status_id 叠加 stacks，不新增条目
## 由 BattleController._apply_pre_battle_statuses() 在战斗开始时读取并施加
var pre_battle_statuses: Array[Dictionary] = []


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
	base_discard_retain = data.discard_retain
	gold = data.base_gold

	# 技能表（槽位 → 技能；skills 为派生列表，供 UI 展示/存档）
	skill_slots = data.get_skill_slot_map()
	skills.assign(skill_slots.values())

	# 大小王引用（不加入牌组，独立系统）
	big_joker = data.big_joker
	little_joker = data.little_joker
	big_joker_used = false
	little_joker_used = false

	# 构建初始牌组（不含大小王）
	draw_pile = DeckFactory.build_character_deck(data)
	discard_pile.clear()
	destroyed_pile.clear()
	pre_battle_statuses.clear()
	# 复用同一实例开新档时，先撤销旧 BUFF 的修正再清空，避免永久残留
	for entry in active_buffs:
		var mods: Dictionary = entry.get("modifiers", {})
		for key in mods.keys():
			remove_modifier(str(key), float(mods[key]))
	active_buffs.clear()
	companions.clear()
	active_companion_id = ""
	max_companions = 1

	Log.d("[CharacterStats] 初始化完成: %s (HP=%d, 牌堆=%d, 技能=%d, 抽牌=%d, 手牌上限=%d, 大王=%s, 小王=%s)" % [
		display_name, max_hp, draw_pile.size(), skills.size(), base_cards_per_turn, base_max_hand_size,
		"有" if big_joker else "无", "有" if little_joker else "无"
	])


## 从存档恢复
## 调用前提：调用方必须先调用 init_from_data 重建基础状态（CharacterData 引用、大小王引用等）。
## 本方法会用存档数据覆盖所有可序列化字段，包括牌堆三件套和技能列表。
## 注意：big_joker / little_joker 是 CharacterData 上的固定引用，由 init_from_data 设置，
##       存档时不重复保存（角色不会在运行时更换大小王）。
func load_from_save(save_data: Dictionary) -> void:
	character_id = save_data.get("character_id", "")
	display_name = save_data.get("display_name", "")
	max_hp = save_data.get("max_hp", 60)
	current_hp = save_data.get("current_hp", 60)

	# 牌堆三件套：从 [{id, corrupted, instance_id}] 反序列化
	# 通过 DeckFactory.get_card_by_id 查回 CardData，再包装为独立 CardInstance
	# 保留 corrupted 和 instance_id 确保腐蚀状态与 UI 选中标识一致
	draw_pile = _deserialize_pile(save_data.get("draw_pile", []))
	discard_pile = _deserialize_pile(save_data.get("discard_pile", []))
	destroyed_pile = _deserialize_pile(save_data.get("destroyed_pile", []))

	base_cards_per_turn = save_data.get("base_cards_per_turn", 5)
	base_max_hand_size = save_data.get("base_max_hand_size", 8)
	base_discard_retain = save_data.get("base_discard_retain", 0)
	modifiers = save_data.get("modifiers", {})
	gold = save_data.get("gold", 0)
	relics = save_data.get("relics", [])
	statistics = save_data.get("statistics", {})
	stage_index = save_data.get("stage_index", 0)
	loop_count = save_data.get("loop_count", 0)

	# 技能：skill_slots 是唯一事实来源
	# 新存档直接恢复 {slot: skill_id}；旧存档只有 skills 数组时按原槽位顺序回填
	var saved_slots: Dictionary = save_data.get("skill_slots", {})
	if not saved_slots.is_empty():
		skill_slots.clear()
		for slot in saved_slots.keys():
			var s := _SkillLibrary.get_skill_by_id(str(saved_slots[slot]))
			if s != null:
				skill_slots[str(slot)] = s
			else:
				push_warning("[CharacterStats] 存档技能不存在，跳过槽位 %s: %s" % [str(slot), str(saved_slots[slot])])
		skills.assign(skill_slots.values())
	else:
		var saved_skills := _deserialize_skills(save_data.get("skills", []))
		if not saved_skills.is_empty():
			var slot_keys := skill_slots.keys()
			for i in range(mini(saved_skills.size(), slot_keys.size())):
				skill_slots[slot_keys[i]] = saved_skills[i]
			skills.assign(skill_slots.values())

	# flags 支持新字典格式；旧存档的字符串数组按 1 迁移
	flags.clear()
	var raw_flags = save_data.get("flags", {})
	if raw_flags is Dictionary:
		for key in raw_flags.keys():
			flags[str(key)] = int(raw_flags[key])
	elif raw_flags is Array:
		for f in raw_flags:
			flags[str(f)] = 1

	# 持续性战斗前置状态
	pre_battle_statuses.clear()
	for entry in save_data.get("pre_battle_statuses", []):
		pre_battle_statuses.append({
			"status_id": str(entry.get("status_id", "")),
			"stacks": int(entry.get("stacks", 1)),
		})

	active_buffs.clear()
	for entry in save_data.get("active_buffs", []):
		if not (entry is Dictionary):
			continue
		active_buffs.append({
			"id": str(entry.get("id", "")),
			"remaining_battles": int(entry.get("remaining_battles", 0)),
			"modifiers": entry.get("modifiers", {}).duplicate(true) if entry.get("modifiers") is Dictionary else {},
		})

	companions.clear()
	for cid in save_data.get("companions", []):
		companions.append(str(cid))
	active_companion_id = str(save_data.get("active_companion_id", ""))
	max_companions = maxi(int(save_data.get("max_companions", 1)), 1)
	if not companions.has(active_companion_id):
		active_companion_id = companions[0] if not companions.is_empty() else ""

	Log.d("[CharacterStats] load_from_save 完成: HP=%d/%d, draw=%d, discard=%d, destroyed=%d, skills=%d" % [
		current_hp, max_hp, draw_pile.size(), discard_pile.size(),
		destroyed_pile.size(), skills.size()
	])


## 导出存档数据
func export_save() -> Dictionary:
	return {
		"character_id": character_id,
		"display_name": display_name,
		"max_hp": max_hp,
		"current_hp": current_hp,
		"draw_pile": _serialize_pile(draw_pile),
		"discard_pile": _serialize_pile(discard_pile),
		"destroyed_pile": _serialize_pile(destroyed_pile),
		"skills": _serialize_skills(skills),
		"skill_slots": _serialize_skill_slots(skill_slots),
		"base_cards_per_turn": base_cards_per_turn,
		"base_max_hand_size": base_max_hand_size,
		"base_discard_retain": base_discard_retain,
		"modifiers": modifiers,
		"gold": gold,
		"relics": relics,
		"flags": flags.duplicate(true),
		"statistics": statistics,
		"stage_index": stage_index,
		"loop_count": loop_count,
		"pre_battle_statuses": pre_battle_statuses,
		"active_buffs": active_buffs.duplicate(true),
		"companions": companions.duplicate(),
		"active_companion_id": active_companion_id,
		"max_companions": max_companions,
	}


## 序列化牌堆：CardInstance -> {id, base_id, corrupted, instance_id, transforms}
## 变牌后 id 可能已经变了，所以必须同时保存 base_id + transforms。
static func _serialize_pile(pile: Array) -> Array:
	var out: Array = []
	for card in pile:
		if not (card is CardInstance):
			push_warning("[CharacterStats] 跳过非 CardInstance 牌: %s" % str(card))
			continue
		var t_list: Array = []
		for t in card.transforms:
			if t != null:
				t_list.append(t.to_dict())
		out.append({
			"id": card.id,
			"base_id": card.get_base_id(),
			"corrupted": card.corrupted,
			"instance_id": card.instance_id,
			"transforms": t_list,
			"statuses": card.serialize_statuses(),
		})
	return out


## 序列化技能槽位：{slot: skill_id}
static func _serialize_skill_slots(slots: Dictionary) -> Dictionary:
	var out := {}
	for slot in slots.keys():
		var s = slots[slot]
		if s is Skill:
			out[str(slot)] = s.id
	return out


## 序列化技能列表：Skill (.tres) -> {id}
## Skill 是纯静态资源（无运行时字段），存 id 即可。
static func _serialize_skills(skills_arr: Array) -> Array:
	var out: Array = []
	for s in skills_arr:
		if not (s is Skill):
			push_warning("[CharacterStats] 跳过非 Skill 资源: %s" % str(s))
			continue
		out.append({"id": s.id})
	return out


## 反序列化牌堆：[{id, base_id, corrupted, instance_id, transforms}] -> Array[CardInstance]
## 旧存档没有 base_id/transforms，按无变化处理。
static func _deserialize_pile(arr: Array) -> Array:
	var out: Array = []
	for entry in arr:
		if not (entry is Dictionary):
			continue
		var card_id: String = str(entry.get("base_id", entry.get("id", "")))
		var data := _DeckFactory.get_card_by_id(card_id)
		if data == null:
			push_warning("[CharacterStats] 存档卡牌不存在，跳过: %s" % card_id)
			continue
		var inst := CardInstance.from_template(data)
		if inst == null:
			continue

		# 恢复变化
		var raw_transforms: Array = entry.get("transforms", [])
		for tdata in raw_transforms:
			var tr = _CardTransform.from_dict(tdata)
			if tr != null:
				inst.transforms.append(tr)
		if not inst.transforms.is_empty():
			inst.recompute()

		# 卡牌状态（新存档）；旧存档只有 corrupted 布尔
		inst.deserialize_statuses(entry.get("statuses", []))

		inst.corrupted = bool(entry.get("corrupted", false))
		var saved_iid: String = str(entry.get("instance_id", ""))
		if not saved_iid.is_empty():
			inst.instance_id = saved_iid
		out.append(inst)
	return out


## 反序列化技能列表：[{id}] -> Array[Skill]
static func _deserialize_skills(arr: Array) -> Array[Skill]:
	var out: Array[Skill] = []
	for entry in arr:
		if not (entry is Dictionary):
			continue
		var skill_id: String = str(entry.get("id", ""))
		var s := _SkillLibrary.get_skill_by_id(skill_id)
		if s == null:
			push_warning("[CharacterStats] 存档技能不存在，跳过: %s" % skill_id)
			continue
		out.append(s)
	return out


# =========================================================
# 属性获取（base + 修正器）
# =========================================================

## 每回合抽牌数 = base + 修正
func get_cards_per_turn() -> int:
	return base_cards_per_turn + int(modifiers.get("cards_per_turn", 0))

## 手牌上限 = base + 修正
func get_max_hand_size() -> int:
	return base_max_hand_size + int(modifiers.get("max_hand_size", 0))

## 弃牌保留数 = base + 修正 + 牌库被动加成
func get_discard_retain() -> int:
	return base_discard_retain + int(modifiers.get("discard_retain", 0)) + passive_discard_retain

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

## 设置某个槽位的技能（商店学习 / 事件替换）
## 槽位名 = PatternTypes.Type 枚举名（PAIR/FLUSH/...）或 CardData.Suit 枚举名（SPADE/HEART/...）
func set_skill_slot(slot: String, new_skill: Skill) -> bool:
	var key := slot.strip_edges().to_upper()
	if key.is_empty() or new_skill == null:
		push_warning("[CharacterStats] set_skill_slot: slot 或 skill 为空")
		return false

	var old_skill = skill_slots.get(key)
	skill_slots[key] = new_skill
	skills.assign(skill_slots.values())
	Events.skill_slots_changed.emit()
	Log.d("[CharacterStats] 技能槽位更新: %s: %s → %s" % [
		key,
		str(old_skill.skill_name) if old_skill != null else "空",
		new_skill.skill_name,
	])
	return true

## 替换技能：找到旧技能所在槽位并替换（保留旧接口）
func replace_skill(old_skill: Skill, new_skill: Skill) -> void:
	for slot in skill_slots.keys():
		if skill_slots[slot] == old_skill:
			set_skill_slot(str(slot), new_skill)
			return
	push_warning("[CharacterStats] replace_skill: 未找到技能 %s" % old_skill.skill_name)

## 兼容旧接口：技能必须绑定槽位才能进入 SkillResolver
func add_skill(_new_skill: Skill) -> void:
	push_warning("[CharacterStats] add_skill 已弃用：请用 set_skill_slot(slot, skill)")

## 移除技能（同时清空对应槽位）
func remove_skill(skill: Skill) -> void:
	for slot in skill_slots.keys():
		if skill_slots[slot] == skill:
			skill_slots.erase(slot)
			skills.assign(skill_slots.values())
			Events.skill_slots_changed.emit()
			Log.d("[CharacterStats] 移除技能: %s（槽位 %s）" % [skill.skill_name, str(slot)])
			return
	push_warning("[CharacterStats] remove_skill: 未找到技能 %s" % skill.skill_name)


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

## 随机销毁 N 张牌（优先从就绪牌堆，不足则从弃牌堆）
func destroy_random_cards(count: int) -> int:
	var destroyed := 0
	# 合并可用牌池（就绪 + 弃牌），记录来源
	var pool: Array = []
	for c in draw_pile:
		pool.append({"card": c, "from_draw": true})
	for c in discard_pile:
		pool.append({"card": c, "from_draw": false})
	# 随机选取并销毁
	RunManager.shuffle_array(pool)
	for i in range(mini(count, pool.size())):
		var entry = pool[i]
		if entry.from_draw:
			draw_pile.erase(entry.card)
		else:
			discard_pile.erase(entry.card)
		destroyed_pile.append(entry.card)
		destroyed += 1
		Log.d("[CharacterStats] 随机销毁: %s" % entry.card.id)
	return destroyed

## 篝火休整：弃牌堆 → 就绪牌堆，洗牌；同时清理“直到休息区”的变化
func rest_at_bonfire() -> void:
	while not discard_pile.is_empty():
		draw_pile.append(discard_pile.pop_front())
	RunManager.shuffle_array(draw_pile)
	on_rest()
	Log.d("[CharacterStats] 篝火休整: 就绪牌堆=%d, 弃牌堆=%d" % [draw_pile.size(), discard_pile.size()])


## 抵达休息区：清理所有“直到休息区”的变牌
func on_rest() -> void:
	var changed := 0
	for pile in [draw_pile, discard_pile, destroyed_pile]:
		for card in pile:
			if card is CardInstance:
				if card.expire_duration(_CardTransform.Duration.UNTIL_REST):
					changed += 1
				if card.expire_card_status_duration(_CardTransform.Duration.UNTIL_REST):
					changed += 1
	if changed > 0:
		Log.d("[CharacterStats] 休息区清理变牌: %d 张" % changed)


# =========================================================
# 生命管理
# =========================================================

## 受伤（跨战斗层面，非战斗内结算）；探索外伤害最低保留 1 HP，避免 0 HP 继续探索
func take_damage_outside_combat(amount: int) -> void:
	current_hp = maxi(current_hp - maxi(amount, 0), 1)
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

## 添加标记（兼容布尔语义：设为 1）
func add_flag(flag: String) -> void:
	if flag.is_empty():
		return
	if int(flags.get(flag, 0)) <= 0:
		flags[flag] = 1
		Log.d("[CharacterStats] 添加标记: %s" % flag)

## 设置标记数值
func set_flag(flag: String, value: int) -> void:
	if flag.is_empty():
		return
	flags[flag] = value
	Log.d("[CharacterStats] 设置标记: %s = %d" % [flag, value])

## 读取标记数值（不存在 = 0）
func get_flag(flag: String) -> int:
	return int(flags.get(flag, 0))

## 检查标记（值 > 0）
func has_flag(flag: String) -> bool:
	return get_flag(flag) > 0

## 移除标记
func remove_flag(flag: String) -> void:
	flags.erase(flag)


# =========================================================
# 持续性战斗前置状态管理
# =========================================================

## 添加一个持续性战斗前置状态（同一 status_id 叠加 stacks）
func add_pre_battle_status(status_id: String, stacks: int = 1) -> void:
	for entry in pre_battle_statuses:
		if entry["status_id"] == status_id:
			entry["stacks"] = int(entry["stacks"]) + stacks
			Log.d("[CharacterStats] 持续状态叠加: %s +%d → %d" % [status_id, stacks, entry["stacks"]])
			return
	pre_battle_statuses.append({"status_id": status_id, "stacks": stacks})
	Log.d("[CharacterStats] 添加持续状态: %s ×%d" % [status_id, stacks])

## 移除一个持续性战斗前置状态
func clear_pre_battle_status(status_id: String) -> void:
	for i in range(pre_battle_statuses.size()):
		if pre_battle_statuses[i]["status_id"] == status_id:
			pre_battle_statuses.remove_at(i)
			Log.d("[CharacterStats] 移除持续状态: %s" % status_id)
			return

## 检查是否有某个持续性战斗前置状态
func has_pre_battle_status(status_id: String) -> bool:
	for entry in pre_battle_statuses:
		if entry["status_id"] == status_id:
			return true
	return false


# =========================================================
# 战斗 BUFF（持续 N 场）
# =========================================================

func add_buff(buff: BattleBuffData) -> void:
	if buff == null:
		return
	var duration := maxi(buff.duration_battles, 1)

	for entry in active_buffs:
		if str(entry.get("id", "")) == buff.id:
			entry["remaining_battles"] = maxi(int(entry.get("remaining_battles", 0)), duration)
			Log.d("[CharacterStats] BUFF 刷新: %s → %d 场" % [buff.buff_name, entry["remaining_battles"]])
			return

	active_buffs.append({
		"id": buff.id,
		"remaining_battles": duration,
		"modifiers": buff.modifiers.duplicate(true),
	})
	for key in buff.modifiers.keys():
		add_modifier(str(key), float(buff.modifiers[key]))
	Log.d("[CharacterStats] 获得 BUFF: %s（%d 场）" % [buff.buff_name, duration])


## 每场战斗结束调用：持续场数 -1，到期移除并撤销 modifiers
func tick_buffs_after_battle() -> void:
	if active_buffs.is_empty():
		return
	var kept: Array[Dictionary] = []
	for entry in active_buffs:
		entry["remaining_battles"] = int(entry.get("remaining_battles", 0)) - 1
		if int(entry["remaining_battles"]) > 0:
			kept.append(entry)
			continue
		var mods: Dictionary = entry.get("modifiers", {})
		for key in mods.keys():
			remove_modifier(str(key), float(mods[key]))
		Log.d("[CharacterStats] BUFF 到期: %s" % str(entry.get("id", "")))
	active_buffs.assign(kept)


func get_buff_remaining(buff_id: String) -> int:
	for entry in active_buffs:
		if str(entry.get("id", "")) == buff_id:
			return int(entry.get("remaining_battles", 0))
	return 0


func has_buff(buff_id: String) -> bool:
	return get_buff_remaining(buff_id) > 0


# =========================================================
# 随从
# =========================================================

func add_companion(id: String) -> bool:
	if id.is_empty() or companions.has(id) or companions.size() >= max_companions:
		return false
	companions.append(id)
	if active_companion_id.is_empty():
		active_companion_id = id
	return true


func has_companion(id: String) -> bool:
	return companions.has(id)


func get_max_companions() -> int:
	return maxi(max_companions, 1)


## 当前出战随从；active 失效时回退到第一个已拥有随从
func get_active_companion_id() -> String:
	if not active_companion_id.is_empty() and companions.has(active_companion_id):
		return active_companion_id
	return companions[0] if not companions.is_empty() else ""


func set_active_companion(id: String) -> bool:
	if not companions.has(id):
		return false
	active_companion_id = id
	return true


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
## _pre_battle_destroyed_count 由 battle_controller 在战斗开始前设置，用于计算战斗中新增销毁数
var _pre_battle_destroyed_count: int = 0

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

	# 统计：战斗中新增的销毁牌数（战后总数 - 战前已有数）
	var destroyed_in_battle := destroyed_pile.size() - _pre_battle_destroyed_count
	if destroyed_in_battle > 0:
		add_stat("cards_destroyed", destroyed_in_battle)
	_pre_battle_destroyed_count = 0

	Log.d("[CharacterStats] 战斗后同步: 就绪=%d, 弃牌=%d, 销毁=%d (战斗中销毁=%d)" % [
		draw_pile.size(), discard_pile.size(), destroyed_pile.size(), destroyed_in_battle
	])
