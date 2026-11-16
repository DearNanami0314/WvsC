class_name SituationPanel
extends CanvasLayer

# =========================================================
# 情况面板 UI
# 职责：全屏可滚动显示角色当前状态 — 装备技能/牌堆/持有型效果
# 按键：F5 或点击「情况」按钮显隐 | ESC 关闭
# =========================================================

@onready var root: Control = $Root
@onready var bg: ColorRect = %BG
@onready var content: RichTextLabel = %Content
@onready var close_button: Button = %CloseButton

var _is_visible: bool = false


func _ready() -> void:
	layer = 100
	root.visible = false
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	close_button.pressed.connect(_on_close_pressed)

	# 面板打开时保持实时刷新
	Events.skill_slots_changed.connect(_refresh_if_visible)
	Events.card_destroyed.connect(func(_card): _refresh_if_visible())
	Events.card_transformed.connect(func(_card, _t): _refresh_if_visible())
	Events.deck_count_changed.connect(func(_d, _c): _refresh_if_visible())


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed:
		return
	if event.keycode == KEY_ESCAPE and _is_visible:
		_set_visible(false)
		get_viewport().set_input_as_handled()
		return


func toggle() -> void:
	_set_visible(not _is_visible)
	if _is_visible:
		_build_content()


func _set_visible(v: bool) -> void:
	_is_visible = v
	root.visible = v


func _on_close_pressed() -> void:
	_set_visible(false)


func _refresh_if_visible() -> void:
	if _is_visible:
		_build_content()


## 拼接所有情况文案
func _build_content() -> void:
	var bbcode := ""
	if RunManager.character_stats == null:
		content.text = "[color=red]无活跃周目[/color]"
		return

	var cs := RunManager.character_stats
	var piles := _live_piles(cs)

	bbcode += _build_skills(cs)
	bbcode += _build_piles(piles)
	bbcode += _build_hold_cards(piles)
	content.text = bbcode


## 战斗中优先读 DeckManager 的实时牌堆；否则读 CharacterStats
func _live_piles(cs: CharacterStats) -> Dictionary:
	var battle = get_tree().root.get_node_or_null("Battle")
	if battle != null:
		var pc = battle.get_node_or_null("PlayerController")
		if pc != null:
			var dm = pc.get("deck_manager")
			if dm != null:
				return {
					"draw": dm.draw_pile,
					"discard": dm.discard_pile,
					"destroyed": dm.destroyed_pile,
				}
	return {
		"draw": cs.draw_pile,
		"discard": cs.discard_pile,
		"destroyed": cs.destroyed_pile,
	}


## 装备的技能（专属技能，不含默认牌型技能）
func _build_skills(cs: CharacterStats) -> String:
	var s := "[b]【装备技能】[/b]\n\n"
	if cs.skills.is_empty():
		s += "（无专属技能）\n\n"
		return s
	for sk in cs.skills:
		if sk and sk is Skill:
			var name: String = sk.skill_name if sk.skill_name else "?"
			var desc: String = sk.description if sk.description else ""
			var pattern: String = _pattern_text(sk.pattern_type)
			s += "[color=yellow]%s[/color]（%s）\n" % [name, pattern]
			if not desc.is_empty():
				s += "  %s\n" % desc
			s += "\n"
	s += "\n"
	return s


## 抽牌堆 / 弃牌堆 / 销毁堆
func _build_piles(piles: Dictionary) -> String:
	var draw: Array = piles.get("draw", [])
	var discard: Array = piles.get("discard", [])
	var destroyed: Array = piles.get("destroyed", [])
	var s := "[b]【牌堆】[/b]\n\n"
	# 抽牌堆
	s += "[color=cyan]抽牌堆 (%d 张)[/color]\n" % draw.size()
	s += _format_card_list(draw)
	s += "\n"
	# 弃牌堆
	s += "[color=cyan]弃牌堆 (%d 张)[/color]\n" % discard.size()
	s += _format_card_list(discard)
	s += "\n"
	# 销毁堆
	if not destroyed.is_empty():
		s += "[color=red]销毁堆 (%d 张)[/color]\n" % destroyed.size()
		s += _format_card_list(destroyed)
		s += "\n"
	s += "\n"
	return s


## 持有型卡牌效果（J牌在牌库中时生效的效果）
func _build_hold_cards(piles: Dictionary) -> String:
	var s := "[b]【生效中的持有型卡牌】[/b]\n\n"
	var hold_cards: Array = []
	# 扫描抽牌堆 + 弃牌堆中所有持有型牌
	for card in piles.get("draw", []):
		if card is CardData and card.card_type == CardData.CardType.PASSIVE_HOLD:
			hold_cards.append(card)
	for card in piles.get("discard", []):
		if card is CardData and card.card_type == CardData.CardType.PASSIVE_HOLD:
			hold_cards.append(card)
	if hold_cards.is_empty():
		s += "（无持有型卡牌）\n\n"
		return s
	for card in hold_cards:
		var cd := card as CardData
		var name: String = cd.display_name if cd.display_name else "?"
		var desc: String = cd.description if cd.description else ""
		var suit: String = _suit_text(cd.suit)
		s += "[color=green]%s[/color]（花色:%s）\n" % [name, suit]
		if not desc.is_empty():
			s += "  %s\n" % desc
		s += "\n"
	s += "\n"
	return s


## 格式化卡牌列表（按花色+点数排序，每行多张）
func _format_card_list(pile: Array) -> String:
	if pile.is_empty():
		return "  （空）\n"
	# 排序：花色升序(♠♥♣♦)，点数升序(1~10+JQK)
	var sorted := pile.duplicate()
	sorted.sort_custom(_compare_cards)
	# 按花色分组显示
	var lines: Array[String] = []
	var current_suit := -1
	var current_line := ""
	for card in sorted:
		if card == null or not (card is CardData):
			continue
		var cd := card as CardData
		if int(cd.suit) != current_suit:
			if not current_line.is_empty():
				lines.append(current_line)
			current_suit = int(cd.suit)
			current_line = _suit_text(current_suit) + ": "
		var rank_text: String = _rank_text(cd.rank)
		if not current_line.ends_with(": "):
			current_line += ", "
		current_line += rank_text
	if not current_line.is_empty():
		lines.append(current_line)
	var result := ""
	for line in lines:
		result += "  " + line + "\n"
	return result


## 排序比较：花色升序，相同花色按点数升序
func _compare_cards(a, b) -> bool:
	if a == null or b == null:
		return false
	if not (a is CardData) or not (b is CardData):
		return false
	var ca := a as CardData
	var cb := b as CardData
	if int(ca.suit) != int(cb.suit):
		return int(ca.suit) < int(cb.suit)
	return ca.rank < cb.rank


func _pattern_text(p: int) -> String:
	match p:
		1: return "单张"
		2: return "对子"
		3: return "三条"
		4: return "顺子"
		5: return "同花"
		6: return "葫芦"
		7: return "四条"
		_: return "未知(%d)" % p


func _suit_text(s: int) -> String:
	match s:
		0: return "♠"
		1: return "♥"
		2: return "♣"
		3: return "♦"
		_: return "?"


func _rank_text(r: int) -> String:
	match r:
		1: return "A"
		11: return "J"
		12: return "Q"
		13: return "K"
		_: return str(r)