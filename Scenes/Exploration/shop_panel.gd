class_name ShopPanel
extends CanvasLayer

# =========================================================
# 商店面板 (Demo 1.0 → Demo 1.7)
# 职责：
#   - 展示随机货架（卡牌 / 技能）
#   - 购买卡牌 → draw_pile
#   - 购买技能 → 替换指定槽位
#   - 刷新货架 / 自选删卡
#   - 交易后保存，离开时清空 shop_state
# =========================================================

const DECK_FACTORY := preload("res://Deck/deck_factory.gd")
const SKILL_LIBRARY := preload("res://Core/Skills/skill_registry.gd")
const ShopRuntimeScript := preload("res://Core/Shop/shop_runtime.gd")
const DETAIL_HOVER := preload("res://Core/Details/detail_hover.gd")
const CARD_DETAIL := preload("res://Core/Details/builders/card_detail_builder.gd")
const SKILL_DETAIL := preload("res://Core/Details/builders/skill_detail_builder.gd")

@onready var panel: Panel = $Panel
@onready var title_label: Label = $Panel/TitleLabel
@onready var gold_label: Label = $Panel/GoldLabel
@onready var message_label: Label = $Panel/MessageLabel
@onready var cards_vbox: VBoxContainer = $Panel/ScrollContainer/CardsVBox
@onready var leave_button: Button = $Panel/LeaveButton

var runtime = null
var _node_id: String = ""


func _ready() -> void:
	visible = false
	leave_button.pressed.connect(_on_leave_pressed)


## 展示商店（由 ExplorationManager 调用）
func show_shop(node: ShopNode) -> void:
	_node_id = node.id
	var cfg: ShopData = node.shop_data
	if cfg == null:
		cfg = ShopData.new()
		push_warning("[ShopPanel] 节点 %s 没有 shop_data，使用默认配置" % node.id)

	runtime = ShopRuntimeScript.new()
	var restored := false
	if RunManager.run_state != null:
		var state: Dictionary = RunManager.run_state.shop_state
		if not state.is_empty() and str(state.get("node_id", "")) == node.id:
			runtime.restore(cfg, state)
			restored = true
	if not restored:
		runtime.setup(cfg, _make_seed(node.id))
		_persist()

	title_label.text = node.display_name
	message_label.text = ""
	_refresh()
	visible = true
	Events.shop_opened.emit(node.id)


func _make_seed(node_id: String) -> int:
	var base := 0
	if RunManager.run_state != null:
		base = RunManager.run_state.run_seed
	return base ^ int(node_id.hash())


# =========================================================
# UI
# =========================================================

func _refresh() -> void:
	if runtime == null:
		return
	var stats: CharacterStats = RunManager.character_stats
	gold_label.text = "知识碎片: %d" % (stats.gold if stats else 0)

	for child in cards_vbox.get_children():
		child.queue_free()

	# 卡牌
	_add_section("卡牌")
	var has_card := false
	for i in range(runtime.offers.size()):
		var offer: Dictionary = runtime.offers[i]
		if str(offer.get("type", "")) == "card":
			has_card = true
			_add_card_offer(i, offer, stats)
	if not has_card:
		cards_vbox.add_child(_make_label("（本次没有卡牌）", 16, false))

	# 技能
	_add_section("技能")
	var has_skill := false
	for i in range(runtime.offers.size()):
		var offer: Dictionary = runtime.offers[i]
		if str(offer.get("type", "")) == "skill":
			has_skill = true
			_add_skill_offer(i, offer, stats)
	if not has_skill:
		cards_vbox.add_child(_make_label("（本次没有技能）", 16, false))

	# 删卡
	if runtime.config != null and runtime.config.remove_enabled:
		_add_remove_row(stats)

	# 刷新
	_add_reroll_row(stats)

	visible = true


func _add_section(title: String) -> void:
	var label := _make_label(title, 24, false)
	label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.45))
	cards_vbox.add_child(label)


func _add_card_offer(index: int, offer: Dictionary, stats: CharacterStats) -> void:
	var data = DECK_FACTORY.get_card_by_id(str(offer.get("id", "")))
	var display_name := str(offer.get("id", "?"))
	if data != null:
		display_name = "%s %s" % [data.get_short_text(), data.display_name]

	var price := int(offer.get("price", 0))
	var h := _make_hbox()
	h.add_child(_make_label(display_name, 18))
	h.add_child(_make_label(_price_text(price, bool(offer.get("is_sale", false))), 18, false))

	var sold := bool(offer.get("sold", false))
	var btn := _make_button("售罄" if sold else "购买")
	btn.disabled = sold or stats == null or stats.gold < price
	btn.pressed.connect(func(): _on_buy(index))
	h.add_child(btn)
	cards_vbox.add_child(h)
	DETAIL_HOVER.attach(h, func(): return CARD_DETAIL.build(data))


func _add_skill_offer(index: int, offer: Dictionary, stats: CharacterStats) -> void:
	var skill = SKILL_LIBRARY.get_skill_by_id(str(offer.get("id", "")))
	var slot_name := str(offer.get("slot", "")).to_upper()
	var display_name := str(offer.get("id", "?"))
	if skill != null:
		display_name = "%s（%s）" % [skill.skill_name, _rarity_text(skill.rarity)]

	var current = null
	if stats != null and not slot_name.is_empty():
		current = stats.skill_slots.get(slot_name)
	var owned: bool = skill != null and current == skill
	var replace_text := "替换 %s" % slot_name
	if current != null:
		replace_text += "（当前：%s）" % current.skill_name

	var price := int(offer.get("price", 0))
	var sold := bool(offer.get("sold", false))
	var h := _make_hbox()
	h.add_child(_make_label(display_name, 18))
	h.add_child(_make_label(replace_text, 16, false))
	h.add_child(_make_label(_price_text(price, bool(offer.get("is_sale", false))), 18, false))

	var btn_text := "售罄" if sold else ("已拥有" if owned else "学习")
	var btn := _make_button(btn_text)
	btn.disabled = (
		sold
		or owned
		or skill == null
		or stats == null
		or stats.gold < price
		or slot_name.is_empty()
		or not stats.skill_slots.has(slot_name)
	)
	btn.pressed.connect(func(): _on_buy_skill(index))
	h.add_child(btn)
	cards_vbox.add_child(h)
	DETAIL_HOVER.attach(h, func(): return SKILL_DETAIL.build(skill, stats))


func _add_remove_row(stats: CharacterStats) -> void:
	_add_section("删除卡牌")
	var cost: int = int(runtime.config.get_remove_cost(runtime.removes_used))
	var used_text := "已用 %d/%d" % [
		runtime.removes_used,
		runtime.config.max_removes if runtime.config.max_removes >= 0 else 99,
	]
	var h := _make_hbox()
	h.add_child(_make_label("删除一张牌（价格 %d，%s）" % [cost, used_text], 18))

	var picker := OptionButton.new()
	picker.add_theme_font_size_override("font_size", 16)
	if stats != null:
		for card in stats.draw_pile:
			if card == null:
				continue
			picker.add_item("%s %s" % [card.get_short_text(), card.display_name])
			picker.set_item_metadata(picker.item_count - 1, card)
	h.add_child(picker)

	var btn := _make_button("删除")
	btn.disabled = (
		stats == null
		or stats.draw_pile.is_empty()
		or stats.gold < cost
		or not runtime.config.can_remove(runtime.removes_used)
	)
	btn.pressed.connect(func(): _on_remove(picker))
	h.add_child(btn)
	cards_vbox.add_child(h)


func _add_reroll_row(stats: CharacterStats) -> void:
	var cost: int = int(runtime.config.get_reroll_cost(runtime.rerolls_used))
	var used_text := "已用 %d/%d" % [
		runtime.rerolls_used,
		runtime.config.max_rerolls if runtime.config.max_rerolls >= 0 else 99,
	]
	var h := _make_hbox()
	h.add_child(_make_label("刷新货架（价格 %d，%s）" % [cost, used_text], 18))
	var btn := _make_button("刷新")
	btn.disabled = (
		stats == null
		or stats.gold < cost
		or not runtime.config.can_reroll(runtime.rerolls_used)
	)
	btn.pressed.connect(_on_reroll)
	h.add_child(btn)
	cards_vbox.add_child(h)


func _make_hbox() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	h.add_theme_constant_override("separation", 12)
	return h


func _make_label(text: String, size: int = 18, expand: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if expand:
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _make_button(text: String, size: int = 18) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	return b


func _price_text(price: int, is_sale: bool) -> String:
	if is_sale:
		return "价格: %d（打折）" % price
	return "价格: %d" % price


func _rarity_text(rarity: int) -> String:
	var names := ["Common", "Uncommon", "Rare", "Legendary"]
	if rarity >= 0 and rarity < names.size():
		return names[rarity]
	return "?"


# =========================================================
# 操作
# =========================================================

func _on_buy(index: int) -> void:
	var stats: CharacterStats = RunManager.character_stats
	var res: Dictionary = runtime.buy(index, stats)
	_after_transaction(res)


func _on_buy_skill(index: int) -> void:
	var stats: CharacterStats = RunManager.character_stats
	var res: Dictionary = runtime.buy(index, stats)
	_after_transaction(res)


func _on_reroll() -> void:
	var stats: CharacterStats = RunManager.character_stats
	var res: Dictionary = runtime.reroll(stats)
	_after_transaction(res)


func _on_remove(picker: OptionButton) -> void:
	var stats: CharacterStats = RunManager.character_stats
	if picker.selected < 0:
		_after_transaction({"ok": false, "message": "请选择要删除的牌"})
		return
	var card = picker.get_item_metadata(picker.selected)
	var res: Dictionary = runtime.remove_card(card, stats)
	_after_transaction(res)


func _after_transaction(res: Dictionary) -> void:
	message_label.text = str(res.get("message", ""))
	if bool(res.get("ok", false)):
		_persist()
		_refresh()


func _persist() -> void:
	if RunManager.run_state != null:
		RunManager.run_state.shop_state = runtime.to_dict(_node_id)
	if RunManager.run_state != null and RunManager.character_stats != null:
		SaveManager.save_game()


func _on_leave_pressed() -> void:
	if RunManager.run_state != null:
		RunManager.run_state.shop_state = {}
		if RunManager.character_stats != null:
			SaveManager.save_game()
	visible = false
	Events.shop_closed.emit()
