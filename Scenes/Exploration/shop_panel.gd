class_name ShopPanel
extends CanvasLayer

# =========================================================
# 商店面板 (Demo 1.0)
# 职责：展示商品卡牌 + 删卡服务 + 离开
#   - 由 ExplorationManager._enter_shop() 调用 show_shop()
#   - 购买：检查金币 → 扣款 → 加卡到 draw_pile
#   - 删卡：检查金币 → 扣款 → 从 draw_pile 移除基础牌到 destroyed_pile
#   - 离开：发射 Events.shop_closed
# =========================================================

@onready var panel: Panel = $Panel
@onready var title_label: Label = $Panel/TitleLabel
@onready var gold_label: Label = $Panel/GoldLabel
@onready var cards_vbox: VBoxContainer = $Panel/ScrollContainer/CardsVBox
@onready var leave_button: Button = $Panel/LeaveButton

var shop_data: ShopData = null
var deletes_used: int = 0


func _ready() -> void:
	visible = false
	leave_button.pressed.connect(_on_leave_pressed)


## 展示商店（由 ExplorationManager 调用）
func show_shop(node: ShopNode) -> void:
	shop_data = node.shop_data
	deletes_used = 0
	title_label.text = node.display_name
	_refresh()


func _refresh() -> void:
	if shop_data == null:
		return

	var stats := RunManager.character_stats
	gold_label.text = "知识碎片: %d" % (stats.gold if stats else 0)

	# 清除旧条目
	for child in cards_vbox.get_children():
		child.queue_free()

	# 商品卡牌
	for i in range(shop_data.card_pool.size()):
		var card := shop_data.card_pool[i]
		if card == null:
			continue
		var price := shop_data.get_card_price(i)
		var hbox := HBoxContainer.new()
		hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var name_label := Label.new()
		name_label.text = "%s %s" % [card.get_short_text(), card.display_name]
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.add_theme_font_size_override("font_size", 18)

		var price_label := Label.new()
		price_label.text = "价格: %d" % price
		price_label.add_theme_font_size_override("font_size", 18)

		var buy_btn := Button.new()
		buy_btn.text = "购买"
		buy_btn.add_theme_font_size_override("font_size", 18)
		buy_btn.disabled = stats == null or stats.gold < price
		var index := i
		buy_btn.pressed.connect(func(): _on_buy_pressed(index))

		hbox.add_child(name_label)
		hbox.add_child(price_label)
		hbox.add_child(buy_btn)
		cards_vbox.add_child(hbox)

	# 删卡服务
	if shop_data.can_delete(deletes_used):
		var cost := shop_data.get_delete_cost(deletes_used)
		var dhbox := HBoxContainer.new()
		dhbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var dlabel := Label.new()
		dlabel.text = "删除一张基础牌 (价格: %d, 已用: %d/%d)" % [cost, deletes_used, shop_data.max_deletes]
		dlabel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dlabel.add_theme_font_size_override("font_size", 18)

		var dbtn := Button.new()
		dbtn.text = "删除"
		dbtn.add_theme_font_size_override("font_size", 18)
		dbtn.disabled = stats == null or stats.gold < cost or not _has_basic_cards()
		dbtn.pressed.connect(_on_delete_pressed)

		dhbox.add_child(dlabel)
		dhbox.add_child(dbtn)
		cards_vbox.add_child(dhbox)

	visible = true


func _on_buy_pressed(index: int) -> void:
	if shop_data == null or index >= shop_data.card_pool.size():
		return
	var price := shop_data.get_card_price(index)
	var stats := RunManager.character_stats
	if stats == null or not stats.spend_gold(price):
		return
	var card := shop_data.card_pool[index]
	var inst := CardInstance.from_template(card)
	if inst:
		stats.add_card_to_draw_pile(inst)
		Log.d("[ShopPanel] 购买: %s (价格: %d, 余额: %d)" % [card.display_name, price, stats.gold])
	_refresh()


func _on_delete_pressed() -> void:
	var stats := RunManager.character_stats
	if stats == null:
		return
	var cost := shop_data.get_delete_cost(deletes_used)
	if not stats.spend_gold(cost):
		return
	# 找第一张基础牌删除
	for i in range(stats.draw_pile.size()):
		var card = stats.draw_pile[i]
		if card and card.card_type == CardData.CardType.NORMAL:
			var removed = stats.draw_pile.pop_at(i)
			stats.destroyed_pile.append(removed)
			Log.d("[ShopPanel] 删除: %s (价格: %d, 余额: %d)" % [removed.display_name, cost, stats.gold])
			break
	deletes_used += 1
	_refresh()


func _has_basic_cards() -> bool:
	var stats := RunManager.character_stats
	if stats == null:
		return false
	for card in stats.draw_pile:
		if card and card.card_type == CardData.CardType.NORMAL:
			return true
	return false


func _on_leave_pressed() -> void:
	visible = false
	Events.shop_closed.emit()
