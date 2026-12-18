class_name RewardService
extends RefCounted

# =========================================================
# 奖励服务 (Demo 1.8-P4)
# 职责：
#   - 根据塔罗牌档案 + 怪物分类池构建奖励 bundle
#   - 支持固定 / 类型随机 / 全局随机
#   - 三选一候选、可跳过
#   - 发放金币/卡牌/技能/BUFF
# =========================================================

const CARD_REGISTRY := preload("res://Generated/card_registry.gd")
const SKILL_REGISTRY := preload("res://Generated/skill_registry.gd")
const CardInstanceScript := preload("res://Core/Cards/card_instance.gd")


## 延迟加载：首次导入时注册表可能还没生成
static func _pool_registry():
	var path := "res://Generated/reward_pool_registry.gd"
	return load(path) if ResourceLoader.exists(path) else null


static func _buff_registry():
	var path := "res://Generated/battle_buff_registry.gd"
	return load(path) if ResourceLoader.exists(path) else null


# =========================================================
# 构建
# =========================================================

static func build_bundle(battle_config, battle_node, tarot_card, enemies: Array,
		_rng: RandomNumberGenerator = null) -> Dictionary:
	var rng := _rng
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()

	var bundle := {
		"gold": 0,
		"cards": [],
		"skills": [],
		"buffs": [],
		"groups": [],
		"display_name": "",
	}

	# 基础金币
	if battle_node != null and int(battle_node.rewards_gold) > 0:
		bundle.gold = int(battle_node.rewards_gold)
	elif battle_config != null:
		bundle.gold = int(battle_config.get_gold_reward())

	var profile = null
	if tarot_card != null:
		profile = tarot_card.reward_profile

	if profile == null:
		_append_legacy_rewards(bundle, battle_node, rng)
		return bundle

	bundle.display_name = str(profile.display_name)
	for entry in profile.entries:
		if entry == null:
			continue
		_apply_entry(bundle, entry, enemies, rng)
	return bundle


static func _append_legacy_rewards(bundle: Dictionary, node, rng: RandomNumberGenerator) -> void:
	if node == null:
		return
	for c in node.rewards_cards:
		if c is CardData:
			bundle.cards.append(c)
	if not node.rewards_random_card_pool.is_empty():
		var pool: Array = node.rewards_random_card_pool
		var pick = pool[rng.randi_range(0, pool.size() - 1)]
		if pick is CardData:
			bundle.cards.append(pick)


static func _apply_entry(bundle: Dictionary, entry: RewardEntryData, enemies: Array, rng: RandomNumberGenerator) -> void:
	match entry.kind:
		RewardEntryData.Kind.Gold:
			var lo := maxi(entry.gold_min, 0)
			var hi := maxi(entry.gold_max, lo)
			bundle.gold += rng.randi_range(lo, hi)
		RewardEntryData.Kind.Card:
			_apply_item_entry(bundle, entry, enemies, rng, "card")
		RewardEntryData.Kind.Skill:
			_apply_item_entry(bundle, entry, enemies, rng, "skill")
		RewardEntryData.Kind.Buff:
			_apply_item_entry(bundle, entry, enemies, rng, "buff")


static func _apply_item_entry(bundle: Dictionary, entry: RewardEntryData, enemies: Array,
		rng: RandomNumberGenerator, kind: String) -> void:
	if entry.mode == RewardEntryData.Mode.Fixed:
		var item = _resolve_fixed(entry.ref_id, kind)
		if item != null:
			_add_auto(bundle, kind, item)
		return

	var pool_ids := _resolve_pool_ids(entry, enemies, kind)
	var candidates := _pick_candidates(pool_ids, kind, maxi(entry.choice_count, entry.pick_count), rng)
	if candidates.is_empty():
		Log.d("[RewardService] 奖励池为空: kind=%s pools=%s" % [kind, str(pool_ids)])
		return

	if entry.choice_count > 0:
		bundle.groups.append({
			"kind": kind,
			"candidates": candidates.slice(0, mini(entry.choice_count, candidates.size())),
			"pick_count": maxi(entry.pick_count, 1),
			"skippable": entry.skippable,
			"label": _group_label(kind, maxi(entry.pick_count, 1)),
		})
	else:
		for i in range(mini(maxi(entry.pick_count, 1), candidates.size())):
			_add_auto(bundle, kind, candidates[i])


static func _add_auto(bundle: Dictionary, kind: String, item) -> void:
	match kind:
		"card":
			bundle.cards.append(item)
		"skill":
			bundle.skills.append(item)
		"buff":
			bundle.buffs.append(item)


static func _group_label(kind: String, pick_count: int) -> String:
	match kind:
		"skill":
			return "选择 %d 个技能" % pick_count
		"buff":
			return "选择 %d 个 BUFF" % pick_count
		_:
			return "选择 %d 张卡牌" % pick_count


# =========================================================
# 池
# =========================================================

static func _resolve_fixed(ref_id: String, kind: String):
	if ref_id.is_empty():
		return null
	match kind:
		"card":
			var c = CARD_REGISTRY.get_entry(ref_id)
			return c if c is CardData else null
		"skill":
			var s = SKILL_REGISTRY.get_entry(ref_id)
			return s if s is Skill else null
		"buff":
			var reg = _buff_registry()
			if reg == null:
				return null
			var b = reg.get_entry(ref_id)
			return b if b is BattleBuffData else null
	return null


static func _resolve_pool_ids(entry: RewardEntryData, enemies: Array, kind: String) -> Array:
	if not entry.pool_id.strip_edges().is_empty():
		return [entry.pool_id.strip_edges()]

	if entry.mode == RewardEntryData.Mode.GlobalRandom:
		return ["global_%s" % _kind_plural(kind)]

	# 类型随机：多敌人池并集
	var out: Array = []
	for e in enemies:
		if e == null:
			continue
		var pool_id := str(e.reward_pool).strip_edges()
		if pool_id.is_empty() and not str(e.type).strip_edges().is_empty():
			pool_id = "%s_%s" % [str(e.type).strip_edges(), _kind_plural(kind)]
		if not pool_id.is_empty() and not out.has(pool_id):
			out.append(pool_id)
	if out.is_empty():
		out.append("global_%s" % _kind_plural(kind))
	return out


static func _kind_plural(kind: String) -> String:
	match kind:
		"skill": return "skills"
		"buff": return "buffs"
		_: return "cards"


static func _pool_kind(kind: String) -> int:
	match kind:
		"skill": return RewardPoolData.Kind.Skill
		"buff": return RewardPoolData.Kind.Buff
		_: return RewardPoolData.Kind.Card


static func _pick_candidates(pool_ids: Array, kind: String, count: int, rng: RandomNumberGenerator,
		registry_override = null) -> Array:
	if count <= 0:
		return []
	var collected := _collect_candidates(pool_ids, kind, registry_override)
	var merged: Array = collected.get("items", [])
	var weights: Dictionary = collected.get("weights", {})
	if merged.is_empty():
		return []
	return _pick_weighted_unique(merged, weights, kind, count, rng)


## 合并多个池的候选，并保留每个候选来自其池的稀有度权重。
## 同一候选被多个池提供时取最高权重，避免并集把同一张牌重复计权。
static func _collect_candidates(pool_ids: Array, kind: String, registry_override = null) -> Dictionary:
	var reg = registry_override if registry_override != null else _pool_registry()
	var items: Array = []
	var weights: Dictionary = {}
	if reg == null:
		return {"items": items, "weights": weights}

	for pid in pool_ids:
		var pool = reg.get_entry(str(pid))
		if not (pool is RewardPoolData):
			continue
		if pool.kind != _pool_kind(kind):
			continue
		var pool_weights := _parse_weights(str(pool.rarity_weights))
		for item in _pool_items(pool, kind):
			var key := _item_key(item, kind)
			var w := _weight_for(item, pool_weights)
			if not weights.has(key):
				items.append(item)
				weights[key] = w
			else:
				weights[key] = maxf(float(weights[key]), w)
	return {"items": items, "weights": weights}


## 单个候选在该池中的权重；池未配置权重时按 1.0 均匀。
## 稀有度不在权重表内的候选权重为 0（该池不提供它），全部为 0 时退化为均匀。
static func _weight_for(item, weights: Dictionary) -> float:
	if weights.is_empty():
		return 1.0
	var r := _rarity_of(item)
	if r < 0:
		return 1.0
	return maxf(float(weights.get(r, 0.0)), 0.0)


static func _pool_items(pool: RewardPoolData, kind: String) -> Array:
	var out: Array = []

	if not pool.explicit_ids.is_empty():
		for id in pool.explicit_ids:
			var item = _resolve_fixed(str(id), kind)
			if item != null:
				out.append(item)
		return out

	match kind:
		"card":
			for id in CARD_REGISTRY.all_entries().keys():
				var c = CARD_REGISTRY.get_entry(str(id))
				if not (c is CardData):
					continue
				if c.is_joker():
					continue
				if c.card_type == CardData.CardType.NORMAL and not pool.include_normal:
					continue
				# 任务/药水默认不进随机奖励池；池显式 include_tags 或 explicit_ids 时可用
				if "quest" in c.tags or "potion" in c.tags:
					var opted_in := ("quest" in pool.include_tags) or ("potion" in pool.include_tags)
					if not opted_in:
						continue
				if not _tags_ok(c.tags, pool.include_tags, pool.exclude_tags):
					continue
				out.append(c)
		"skill":
			for s in SKILL_REGISTRY.all_values():
				if not (s is Skill):
					continue
				if s.get_slot_name().is_empty():
					continue
				out.append(s)
		"buff":
			var reg = _buff_registry()
			if reg == null:
				return []
			for b in reg.all_values():
				if b is BattleBuffData:
					out.append(b)
	return out


static func _tags_ok(tags: PackedStringArray, include_tags: PackedStringArray, exclude_tags: PackedStringArray) -> bool:
	for t in exclude_tags:
		if t in tags:
			return false
	if include_tags.is_empty():
		return true
	for t in include_tags:
		if t in tags:
			return true
	return false


# =========================================================
# 权重抽取
# =========================================================

static func _pick_weighted_unique(items: Array, weights: Dictionary, kind: String,
		count: int, rng: RandomNumberGenerator) -> Array:
	var remaining := items.duplicate()
	var out: Array = []
	while out.size() < count and not remaining.is_empty():
		var total := 0.0
		for item in remaining:
			total += maxf(float(weights.get(_item_key(item, kind), 0.0)), 0.0)

		var picked = null
		if total <= 0.0:
			picked = remaining[rng.randi_range(0, remaining.size() - 1)]
		else:
			var roll := rng.randf() * total
			var acc := 0.0
			var last_positive = null
			for item in remaining:
				var w := maxf(float(weights.get(_item_key(item, kind), 0.0)), 0.0)
				if w <= 0.0:
					continue
				last_positive = item
				acc += w
				if roll <= acc:
					picked = item
					break
			if picked == null:
				picked = last_positive

		if picked == null:
			break
		out.append(picked)
		remaining.erase(picked)
	return out


static func _parse_weights(text: String) -> Dictionary:
	var out := {}
	for part in text.split("|", false):
		var kv := part.split(":", false)
		if kv.size() != 2:
			continue
		var key := str(kv[0]).strip_edges().to_upper()
		if not CardData.Rarity.has(key):
			continue
		out[int(CardData.Rarity[key])] = float(str(kv[1]).strip_edges().to_float())
	return out


static func _rarity_of(item) -> int:
	if item is CardData:
		return int(item.rarity)
	if item is Skill:
		return int(item.rarity)
	return -1


static func _item_key(item, kind: String) -> String:
	if item == null:
		return "?"
	return "%s:%s" % [kind, str(item.id)]


# =========================================================
# 发放
# =========================================================

static func grant(bundle: Dictionary, selections: Dictionary, stats) -> Dictionary:
	var summary := {"gold": 0, "cards": 0, "skills": 0, "buffs": 0}
	if bundle.is_empty() or stats == null:
		return summary

	var gold := int(bundle.get("gold", 0))
	if gold > 0:
		stats.add_gold(gold)
		summary.gold = gold

	for c in bundle.get("cards", []):
		if _grant_card(c, stats):
			summary.cards += 1
	for s in bundle.get("skills", []):
		if _grant_skill(s, stats):
			summary.skills += 1
	for b in bundle.get("buffs", []):
		if _grant_buff(b, stats):
			summary.buffs += 1

	var groups: Array = bundle.get("groups", [])
	for i in range(groups.size()):
		var group: Dictionary = groups[i]
		var chosen: Array = []
		if selections.has(i):
			chosen = selections[i]
		elif selections.has(str(i)):
			chosen = selections[str(i)]
		if chosen.is_empty():
			if bool(group.get("skippable", true)):
				continue
			var candidates: Array = group.get("candidates", [])
			if not candidates.is_empty():
				chosen = [candidates[0]]
		for item in chosen:
			match str(group.get("kind", "")):
				"card":
					if _grant_card(item, stats):
						summary.cards += 1
				"skill":
					if _grant_skill(item, stats):
						summary.skills += 1
				"buff":
					if _grant_buff(item, stats):
						summary.buffs += 1
	return summary


static func _grant_card(card, stats) -> bool:
	if not (card is CardData):
		return false
	var inst = CardInstanceScript.from_template(card)
	if inst == null:
		return false
	stats.add_card_to_draw_pile(inst)
	return true


static func _grant_skill(skill, stats) -> bool:
	if not (skill is Skill):
		return false
	var slot: String = skill.get_slot_name()
	if slot.is_empty():
		Log.d("[RewardService] 技能没有槽位，跳过: %s" % skill.skill_name)
		return false
	return stats.set_skill_slot(slot, skill)


static func _grant_buff(buff, stats) -> bool:
	if not (buff is BattleBuffData):
		return false
	stats.add_buff(buff)
	return true


## UI 用：技能会替换哪个槽位、当前是什么
static func get_skill_slot_text(skill, stats) -> String:
	if not (skill is Skill):
		return ""
	var slot: String = skill.get_slot_name()
	if slot.is_empty():
		return "无可用槽位"
	var current = stats.skill_slots.get(slot) if stats != null else null
	var current_name := str(current.skill_name) if current != null else "空"
	return "替换 %s 槽位（当前：%s）" % [slot, current_name]
