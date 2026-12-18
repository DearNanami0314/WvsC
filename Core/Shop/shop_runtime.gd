class_name ShopRuntime
extends RefCounted

# =========================================================
# 商店运行时 (Demo 1.7)
# 职责：
#   - 按 ShopData 配置生成随机货架（卡牌 + 技能）
#   - 维护售罄 / 刷新 / 删卡次数
#   - 购买卡牌 → 加入 draw_pile
#   - 购买技能 → 替换指定槽位
#   - 删卡 → draw_pile → destroyed_pile
#   - to_dict / from_dict 供存档恢复
# =========================================================

const CARD_REGISTRY := preload("res://Generated/card_registry.gd")
const SKILL_REGISTRY := preload("res://Generated/skill_registry.gd")
const SHOP_PRICING := preload("res://Core/Shop/shop_pricing.gd")
const DECK_FACTORY := preload("res://Deck/deck_factory.gd")

## 商品条目：{type:"card"|"skill", id:String, price:int, sold:bool, is_sale:bool}
var offers: Array = []
var rerolls_used: int = 0
var removes_used: int = 0

var config: ShopData = null
var _rng := RandomNumberGenerator.new()
var _seed: int = 0


# =========================================================
# 初始化 / 存档
# =========================================================

func setup(cfg: ShopData, seed_value: int) -> void:
	config = cfg
	rerolls_used = 0
	removes_used = 0
	_seed = seed_value
	_rng = RandomNumberGenerator.new()
	_rng.seed = _seed
	generate()


func restore(cfg: ShopData, data: Dictionary) -> void:
	config = cfg
	rerolls_used = int(data.get("rerolls_used", 0))
	removes_used = int(data.get("removes_used", 0))
	_seed = int(data.get("rng_seed", 0))
	_rng = RandomNumberGenerator.new()
	_rng.seed = _seed
	offers.clear()
	for entry in data.get("offers", []):
		if not (entry is Dictionary):
			continue
		var type := str(entry.get("type", "card"))
		var offer_id := str(entry.get("id", ""))
		var slot_name := str(entry.get("slot", ""))
		# 兼容旧 shop_state（没有 slot 字段）
		if type == "skill" and slot_name.is_empty():
			var s = SKILL_REGISTRY.get_entry(offer_id)
			if s is Skill:
				slot_name = s.get_slot_name()
		offers.append({
			"type": type,
			"id": offer_id,
			"price": int(entry.get("price", 0)),
			"sold": bool(entry.get("sold", false)),
			"is_sale": bool(entry.get("is_sale", false)),
			"slot": slot_name,
		})


func to_dict(node_id: String) -> Dictionary:
	return {
		"node_id": node_id,
		"offers": offers.duplicate(true),
		"rerolls_used": rerolls_used,
		"removes_used": removes_used,
		"rng_seed": _seed,
	}


# =========================================================
# 生成
# =========================================================

func generate() -> void:
	offers.clear()
	if config == null:
		return
	var used := {}
	_generate_cards(used)
	_generate_skills(used)
	_apply_sales()


func _generate_cards(used: Dictionary) -> void:
	var pool := _card_pool()
	if pool.is_empty():
		return
	var guard := 0
	while _count_type("card") < config.card_offer_count and guard < 100:
		guard += 1
		var card: CardData = _pick_by_weights(pool, config.card_rarity_weights)
		if card == null:
			break
		var key := "card:" + card.id
		if used.has(key):
			continue
		used[key] = true
		offers.append(_make_offer("card", card.id, card.rarity))


func _generate_skills(used: Dictionary) -> void:
	var pool := _skill_pool()
	if pool.is_empty():
		return
	var guard := 0
	while _count_type("skill") < config.skill_offer_count and guard < 100:
		guard += 1
		var skill: Skill = _pick_by_weights(pool, config.skill_rarity_weights)
		if skill == null:
			break
		var slot_name: String = skill.get_slot_name()
		if slot_name.is_empty():
			continue
		var key := "skill:" + skill.id
		if used.has(key):
			continue
		used[key] = true
		offers.append(_make_offer("skill", skill.id, skill.rarity, slot_name))


func _make_offer(type: String, id: String, rarity: int, slot_name: String = "") -> Dictionary:
	return {
		"type": type,
		"id": id,
		"price": SHOP_PRICING.roll_price(rarity, _rng),
		"sold": false,
		"is_sale": false,
		"slot": slot_name,
	}


func _apply_sales() -> void:
	if config == null or config.sale_chance <= 0.0:
		return
	for offer in offers:
		if _rng.randf() < config.sale_chance:
			offer["is_sale"] = true
			offer["price"] = maxi(1, int(round(float(offer["price"]) * config.sale_ratio)))


func _count_type(type: String) -> int:
	var n := 0
	for o in offers:
		if str(o.get("type", "")) == type:
			n += 1
	return n


func _card_pool() -> Array:
	var out: Array = []
	for id in CARD_REGISTRY.all_entries().keys():
		var c = CARD_REGISTRY.get_entry(str(id))
		if not (c is CardData):
			continue
		if c.card_type == CardData.CardType.BIG_JOKER or c.card_type == CardData.CardType.SMALL_JOKER:
			continue
		if c.card_type == CardData.CardType.NORMAL and not config.include_normal_cards:
			continue
		# 任务道具 / 药水：只能由固定奖励或指定池获得，不进商店
		if "quest" in c.tags or "potion" in c.tags:
			continue
		out.append(c)
	return out


func _skill_pool() -> Array:
	var out: Array = []
	for s in SKILL_REGISTRY.all_values():
		if s is Skill and not s.get_slot_name().is_empty():
			out.append(s)
	return out


## 按稀有度权重抽一个对象；对象需有 rarity 字段
func _pick_by_weights(pool: Array, weights_text: String) -> Variant:
	if pool.is_empty():
		return null
	var by_rarity := {}
	for item in pool:
		var r := int(item.get("rarity"))
		if not by_rarity.has(r):
			by_rarity[r] = []
		by_rarity[r].append(item)

	var weights := _parse_weights(weights_text)
	var total := 0.0
	var available: Array = []
	for r in weights.keys():
		if by_rarity.has(r) and weights[r] > 0.0:
			available.append(r)
			total += float(weights[r])
	if available.is_empty() or total <= 0.0:
		return pool[_rng.randi_range(0, pool.size() - 1)]

	var roll := _rng.randf() * total
	var acc := 0.0
	var chosen_rarity: int = int(available[0])
	for r in available:
		acc += float(weights[r])
		if roll <= acc:
			chosen_rarity = int(r)
			break

	var candidates: Array = by_rarity[chosen_rarity]
	return candidates[_rng.randi_range(0, candidates.size() - 1)]


func _parse_weights(text: String) -> Dictionary:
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


# =========================================================
# 购买 / 刷新 / 删卡
# =========================================================

func get_offer(index: int) -> Dictionary:
	if index < 0 or index >= offers.size():
		return {}
	return offers[index]


func buy(index: int, stats: CharacterStats) -> Dictionary:
	if config == null or stats == null:
		return {"ok": false, "message": "商店未初始化"}
	var offer := get_offer(index)
	if offer.is_empty():
		return {"ok": false, "message": "商品不存在"}
	if bool(offer.get("sold", false)):
		return {"ok": false, "message": "已售罄"}

	var price := int(offer.get("price", 0))
	if stats.gold < price:
		return {"ok": false, "message": "知识碎片不足"}

	if str(offer.get("type", "")) == "card":
		var data := DECK_FACTORY.get_card_by_id(str(offer.get("id", "")))
		if data == null:
			return {"ok": false, "message": "卡牌数据缺失"}
		var inst := CardInstance.from_template(data)
		if inst == null:
			return {"ok": false, "message": "卡牌实例化失败"}
		if not stats.spend_gold(price):
			return {"ok": false, "message": "知识碎片不足"}
		stats.add_card_to_draw_pile(inst)
		offer["sold"] = true
		return {"ok": true, "message": "已购买 %s" % data.display_name}

	if str(offer.get("type", "")) == "skill":
		var skill = SKILL_REGISTRY.get_entry(str(offer.get("id", "")))
		if not (skill is Skill):
			return {"ok": false, "message": "技能数据缺失"}
		var slot_name := str(offer.get("slot", "")).strip_edges().to_upper()
		if slot_name.is_empty():
			return {"ok": false, "message": "该技能没有对应槽位"}
		if not stats.skill_slots.has(slot_name):
			return {"ok": false, "message": "角色没有槽位 %s" % slot_name}
		if stats.skill_slots.get(slot_name) == skill:
			return {"ok": false, "message": "该槽位已拥有此技能"}
		if not stats.spend_gold(price):
			return {"ok": false, "message": "知识碎片不足"}
		if not stats.set_skill_slot(slot_name, skill):
			# 退款（set 失败时）
			stats.add_gold(price)
			return {"ok": false, "message": "槽位装配失败"}
		offer["sold"] = true
		return {"ok": true, "message": "已学习 %s（替换 %s）" % [skill.skill_name, slot_name]}

	return {"ok": false, "message": "未知商品类型"}


func reroll(stats: CharacterStats) -> Dictionary:
	if config == null or stats == null:
		return {"ok": false, "message": "商店未初始化"}
	if not config.can_reroll(rerolls_used):
		return {"ok": false, "message": "刷新次数已用完"}
	var cost := config.get_reroll_cost(rerolls_used)
	if stats.gold < cost:
		return {"ok": false, "message": "知识碎片不足（刷新需要 %d）" % cost}
	if not stats.spend_gold(cost):
		return {"ok": false, "message": "知识碎片不足"}
	rerolls_used += 1
	generate()
	return {"ok": true, "message": "已刷新（花费 %d）" % cost}


func remove_card(card, stats: CharacterStats) -> Dictionary:
	if config == null or stats == null:
		return {"ok": false, "message": "商店未初始化"}
	if not config.can_remove(removes_used):
		return {"ok": false, "message": "删卡次数已用完"}
	if card == null or not stats.draw_pile.has(card):
		return {"ok": false, "message": "该牌不在就绪牌堆"}
	var cost := config.get_remove_cost(removes_used)
	if stats.gold < cost:
		return {"ok": false, "message": "知识碎片不足（删卡需要 %d）" % cost}
	if not stats.spend_gold(cost):
		return {"ok": false, "message": "知识碎片不足"}
	stats.draw_pile.erase(card)
	stats.destroyed_pile.append(card)
	removes_used += 1
	return {"ok": true, "message": "已删除 %s" % card.display_name}
