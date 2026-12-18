extends Node

# =========================================================
# Demo 1.7 P3 商店回归测试
# 覆盖：
#   - 随机货架生成（卡牌 + 技能）
#   - 购买卡牌 / 购买技能（替换槽位）
#   - 刷新 / 删卡
#   - to_dict / restore
#   - RunState.shop_state 存档
#   - 初始金币 / 商店节点引用
#   - ShopPanel UI 可实例化并展示
# =========================================================

const ShopRuntimeScript := preload("res://Core/Shop/shop_runtime.gd")
const ShopPricingScript := preload("res://Core/Shop/shop_pricing.gd")
const SkillLibraryScript := preload("res://Core/Skills/skill_registry.gd")
const NODE_INDEX := preload("res://Core/Run/node_index.gd")

var _failures := 0


func _ready() -> void:
	Log.d("[test_shop_runtime] ====== START ======")
	_failures = 0

	var cfg: ShopData = load("res://Data/Shops/hermit_shop.tres") as ShopData
	_assert_true("商店配置可加载", cfg != null)
	if cfg == null:
		_finish()
		return
	_assert_eq("配置 id", cfg.id, "hermit_shop")
	_assert_eq("卡牌商品数", str(cfg.card_offer_count), "3")
	_assert_eq("技能商品数", str(cfg.skill_offer_count), "1")
	_assert_eq("每店删卡上限", str(cfg.max_removes), "1")

	var merlin: CharacterData = load("res://Data/merlin.tres") as CharacterData
	var cs := CharacterStats.new()
	cs.init_from_data(merlin)
	cs.gold = 500

	# ---------- 1. 生成 ----------
	var rt = ShopRuntimeScript.new()
	rt.setup(cfg, 12345)
	_assert_eq("货架总数", str(rt.offers.size()), str(cfg.card_offer_count + cfg.skill_offer_count))
	_assert_eq("卡牌数量", str(_count_type(rt.offers, "card")), str(cfg.card_offer_count))
	_assert_eq("技能数量", str(_count_type(rt.offers, "skill")), str(cfg.skill_offer_count))

	# 确定性
	var rt_same = ShopRuntimeScript.new()
	rt_same.setup(cfg, 12345)
	_assert_true("同种子货架一致", _offer_ids(rt.offers) == _offer_ids(rt_same.offers))

	# 价格合法
	var price_ok := true
	for offer in rt.offers:
		var p := int(offer.get("price", 0))
		if p <= 0:
			price_ok = false
	if not price_ok:
		Log.d("[test_shop_runtime] 价格异常: %s" % str(rt.offers))
	_assert_true("所有价格 > 0", price_ok)

	# ---------- 2. 买卡 ----------
	var card_index := _first_offer_index(rt.offers, "card")
	_assert_true("存在卡牌商品", card_index >= 0)
	if card_index >= 0:
		var gold_before := cs.gold
		var deck_before := cs.draw_pile.size()
		var price := int(rt.offers[card_index]["price"])
		var res: Dictionary = rt.buy(card_index, cs)
		_assert_true("买卡成功: %s" % str(res), bool(res.get("ok", false)))
		_assert_eq("买卡后金币", str(cs.gold), str(gold_before - price))
		_assert_eq("买卡后牌组 +1", str(cs.draw_pile.size()), str(deck_before + 1))
		_assert_true("卡牌已售罄", bool(rt.offers[card_index]["sold"]))
		var res2: Dictionary = rt.buy(card_index, cs)
		_assert_true("重复购买失败", not bool(res2.get("ok", true)))

	# ---------- 3. 买技能 ----------
	var skill_index := _first_offer_index(rt.offers, "skill")
	_assert_true("存在技能商品", skill_index >= 0)
	if skill_index >= 0:
		var skill_id := str(rt.offers[skill_index]["id"])
		var skill = SkillLibraryScript.get_skill_by_id(skill_id)
		var target_slot := str(rt.offers[skill_index].get("slot", ""))
		_assert_true("技能商品带槽位", not target_slot.is_empty())
		_assert_true("角色拥有该槽位", cs.skill_slots.has(target_slot))

		# 确保目标槽位当前不是同一个技能（否则会走“已拥有”分支）
		var placeholder = null
		for pid in ["swift_strike", "bulwark", "focus_draw"]:
			var p = SkillLibraryScript.get_skill_by_id(pid)
			if p != null and p != skill:
				placeholder = p
				break
		if placeholder != null and cs.skill_slots.has(target_slot):
			cs.set_skill_slot(target_slot, placeholder)

		var gold_before := cs.gold
		var price := int(rt.offers[skill_index]["price"])
		var res: Dictionary = rt.buy(skill_index, cs)
		_assert_true("买技能成功: %s" % str(res), bool(res.get("ok", false)))
		_assert_eq("买技能后金币", str(cs.gold), str(gold_before - price))
		_assert_true("目标槽位已替换为 %s" % skill_id,
			cs.skill_slots.get(target_slot) == skill)
		_assert_true("技能已售罄", bool(rt.offers[skill_index]["sold"]))

	# ---------- 4. 刷新 ----------
	var gold_before_reroll := cs.gold
	var res_r: Dictionary = rt.reroll(cs)
	_assert_true("刷新成功: %s" % str(res_r), bool(res_r.get("ok", false)))
	_assert_eq("刷新次数", str(rt.rerolls_used), "1")
	_assert_true("刷新后卖空状态重置", _count_sold(rt.offers) == 0)
	_assert_true("刷新扣钱", cs.gold < gold_before_reroll)

	# ---------- 5. 删卡 ----------
	var card_to_remove = cs.draw_pile[0]
	var draw_before := cs.draw_pile.size()
	var destroyed_before := cs.destroyed_pile.size()
	var gold_before_remove := cs.gold
	var res_d: Dictionary = rt.remove_card(card_to_remove, cs)
	_assert_true("删卡成功: %s" % str(res_d), bool(res_d.get("ok", false)))
	_assert_eq("删卡后 draw -1", str(cs.draw_pile.size()), str(draw_before - 1))
	_assert_eq("删卡后 destroyed +1", str(cs.destroyed_pile.size()), str(destroyed_before + 1))
	_assert_true("删卡扣钱", cs.gold < gold_before_remove)
	_assert_eq("删卡次数", str(rt.removes_used), "1")
	var res_d2: Dictionary = rt.remove_card(cs.draw_pile[0], cs)
	_assert_true("每店只能删一次", not bool(res_d2.get("ok", true)))

	# ---------- 6. to_dict / restore ----------
	var d: Dictionary = rt.to_dict("hermit_shop")
	var rt2 = ShopRuntimeScript.new()
	rt2.restore(cfg, d)
	_assert_eq("restore 货架数", str(rt2.offers.size()), str(rt.offers.size()))
	_assert_eq("restore 刷新次数", str(rt2.rerolls_used), str(rt.rerolls_used))
	_assert_eq("restore 删卡次数", str(rt2.removes_used), str(rt.removes_used))
	_assert_true("restore 货架一致", _offer_ids(rt2.offers) == _offer_ids(rt.offers))

	# ---------- 7. RunState.shop_state ----------
	var rs := RunState.new()
	rs.shop_state = d
	var saved: Dictionary = rs.export_save()
	_assert_true("RunState 保存 shop_state", saved.has("shop_state"))
	var rs2 := RunState.new()
	rs2.load_from_save(saved)
	_assert_eq("RunState 恢复 shop_state.node_id",
		str(rs2.shop_state.get("node_id", "")), "hermit_shop")

	# ---------- 8. 初始金币 / 商店节点 ----------
	var campaign: CampaignData = load("res://Data/Campaigns/gate_of_boundary.tres") as CampaignData
	if campaign != null:
		_assert_eq("初始金币 20", str(campaign.starting_gold), "20")
		var run_cfg = RunManager._build_run_config_from_campaign(campaign)
		_assert_true("RunConfig 继承初始金币",
			run_cfg != null and run_cfg.starting_gold == 20)

	var node: ShopNode = NODE_INDEX.load_node("hermit_shop") as ShopNode
	_assert_true("hermit_shop 节点可加载", node != null)
	if node != null:
		_assert_true("节点引用 ShopData", node.shop_data != null)
		if node.shop_data != null:
			_assert_eq("节点商店 id", node.shop_data.id, "hermit_shop")

	# ---------- 9. UI 冒烟 ----------
	await _test_shop_panel(node, merlin)

	_finish()


func _test_shop_panel(node: ShopNode, merlin: CharacterData) -> void:
	if node == null:
		_assert_true("ShopPanel 测试跳过（无节点）", false)
		return
	var scene = load("res://Scenes/Exploration/shop_panel.tscn")
	_assert_true("ShopPanel 可加载", scene != null)
	if scene == null:
		return

	# 避免 SaveManager 写档：run_state 置空，character_stats 保留
	var old_run = RunManager.run_state
	var old_stats = RunManager.character_stats
	RunManager.run_state = null
	RunManager.character_stats = CharacterStats.new()
	RunManager.character_stats.init_from_data(merlin)
	RunManager.character_stats.gold = 100

	var panel = scene.instantiate()
	add_child(panel)
	await get_tree().process_frame
	panel.show_shop(node)
	await get_tree().process_frame
	var vbox = panel.get_node_or_null("Panel/ScrollContainer/CardsVBox")
	_assert_true("ShopPanel 生成商品行", vbox != null and vbox.get_child_count() > 0)
	_assert_eq("ShopPanel 余额", panel.get_node("Panel/GoldLabel").text, "知识碎片: 100")

	panel.queue_free()
	RunManager.run_state = old_run
	RunManager.character_stats = old_stats


# =========================================================
# 辅助
# =========================================================

func _count_type(offers: Array, type: String) -> int:
	var n := 0
	for o in offers:
		if str(o.get("type", "")) == type:
			n += 1
	return n


func _count_sold(offers: Array) -> int:
	var n := 0
	for o in offers:
		if bool(o.get("sold", false)):
			n += 1
	return n


func _first_offer_index(offers: Array, type: String) -> int:
	for i in range(offers.size()):
		if str(offers[i].get("type", "")) == type and not bool(offers[i].get("sold", false)):
			return i
	return -1


func _offer_ids(offers: Array) -> Array:
	var out: Array = []
	for o in offers:
		out.append("%s:%s" % [str(o.get("type", "")), str(o.get("id", ""))])
	return out


func _finish() -> void:
	Log.d("[test_shop_runtime] ====== END ======")
	if _failures > 0:
		Log.d("[test_shop_runtime] FAIL: %d cases" % _failures)
		get_tree().quit(1)
	else:
		Log.d("[test_shop_runtime] ALL PASS")
		preload("res://Core/Debug/headless_exit.gd").success()


func _assert_eq(label: String, actual: Variant, expected: Variant) -> void:
	if str(actual) == str(expected):
		Log.d("  PASS %s" % label)
		return
	_failures += 1
	Log.d("  FAIL %s: actual=%s expected=%s" % [label, str(actual), str(expected)])


func _assert_true(label: String, cond: bool) -> void:
	if cond:
		Log.d("  PASS %s" % label)
		return
	_failures += 1
	Log.d("  FAIL %s (期望 true)" % label)
