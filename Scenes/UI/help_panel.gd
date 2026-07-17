class_name HelpPanel
extends CanvasLayer

# =========================================================
# 帮助面板 UI
# 职责：全屏可滚动显示游戏说明 — 基本操作/技能/状态/卡牌
# 按键：F3 或点击「帮助」按钮显隐 | ESC 关闭
# =========================================================
# 注意：用 preload 硬编码资源引用，不依赖 DirAccess 扫描目录。
# 原因：DirAccess.open("res://...") 在导出的 exe 中可能无法列举
# PCK 内的 .tres 文件，导致帮助内容为空。

const SKILL_RESOURCES: Array = [
	preload("res://Data/Skills/single_slash.tres"),
	preload("res://Data/Skills/single_spade.tres"),
	preload("res://Data/Skills/single_heart.tres"),
	preload("res://Data/Skills/single_club.tres"),
	preload("res://Data/Skills/single_diamond.tres"),
	preload("res://Data/Skills/pair_double_strike.tres"),
	preload("res://Data/Skills/three_great_bash.tres"),
	preload("res://Data/Skills/straight_storm_blade.tres"),
	preload("res://Data/Skills/flush_element_burst.tres"),
	preload("res://Data/Skills/full_house_iron_assault.tres"),
	preload("res://Data/Skills/four_kind_ruin_fist.tres"),
	preload("res://Data/Skills/merlin_pair_heal.tres"),
	preload("res://Data/Skills/merlin_straight_dmg.tres"),
	preload("res://Data/Skills/merlin_flush_shield.tres"),
]

const STATUS_RESOURCES: Array = [
	preload("res://Data/Statuses/thorns.tres"),
	preload("res://Data/Statuses/poison.tres"),
	preload("res://Data/Statuses/berserk.tres"),
	preload("res://Data/Statuses/avalon_protection.tres"),
	preload("res://Data/Statuses/pressure.tres"),
	preload("res://Data/Statuses/suppress.tres"),
	preload("res://Data/Statuses/fraying.tres"),
	preload("res://Data/Statuses/strength.tres"),
	preload("res://Data/Statuses/vigor.tres"),
	preload("res://Data/Statuses/vulnerable.tres"),
	preload("res://Data/Statuses/divine_shield.tres"),
]

const CARD_RESOURCES: Array = [
	preload("res://Data/Cards/spades_j.tres"),
	preload("res://Data/Cards/hearts_j.tres"),
	preload("res://Data/Cards/clubs_j.tres"),
	preload("res://Data/Cards/diamonds_j.tres"),
	preload("res://Data/Cards/spades_q.tres"),
	preload("res://Data/Cards/hearts_q.tres"),
	preload("res://Data/Cards/clubs_q.tres"),
	preload("res://Data/Cards/diamonds_q.tres"),
	preload("res://Data/Cards/spades_k.tres"),
	preload("res://Data/Cards/hearts_k.tres"),
	preload("res://Data/Cards/clubs_k.tres"),
	preload("res://Data/Cards/diamonds_k.tres"),
	preload("res://Data/Cards/joker_big.tres"),
	preload("res://Data/Cards/joker_small.tres"),
]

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
	_build_content()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed:
		return
	if event.keycode == KEY_ESCAPE and _is_visible:
		_set_visible(false)
		get_viewport().set_input_as_handled()
		return


func toggle() -> void:
	_set_visible(not _is_visible)


func _set_visible(v: bool) -> void:
	_is_visible = v
	root.visible = v


func _on_close_pressed() -> void:
	_set_visible(false)


## 拼接所有帮助文案
func _build_content() -> void:
	var bbcode := ""
	bbcode += _build_basic_controls()
	bbcode += _build_skill_list()
	bbcode += _build_status_list()
	bbcode += _build_card_list()
	content.text = bbcode


# =========================================================
# 文案构建
# =========================================================

## 基本操作
func _build_basic_controls() -> String:
	var s := "[b]【基本操作】[/b]\n"
	s += "\n"
	s += "[color=cyan]战斗阶段：[/color]\n"
	s += "• 玩家回合：摸牌 → 出牌 → 弃牌 → 结束\n"
	s += "• 敌方回合：所有敌人依次行动\n"
	s += "\n"
	s += "[color=cyan]出牌规则：[/color]\n"
	s += "• 单张：任意一张牌（每回合不限次数）\n"
	s += "• 非单张牌型：对子/顺子/同花/三条/葫芦/四条（每回合各 1 次）\n"
	s += "• K 牌：单独打出时可右键切换「特殊技能 / 通用花色单张」\n"
	s += "\n"
	s += "[color=cyan]快捷键：[/color]\n"
	s += "• F1：打开/关闭存档面板\n"
	s += "• F2：打开/关闭日志面板（日志内 Tab 切换简略/详细）\n"
	s += "• F3：打开/关闭本帮助面板\n"
	s += "• S：理牌（按点数+花色排序手牌）\n"
	s += "• ESC：关闭当前打开的覆盖层\n"
	s += "• 右键 SkillToken：K 牌单独打出时切换特殊/通用技能\n"
	s += "\n"
	s += "[color=cyan]战斗指令（日志面板输入框）：[/color]\n"
	s += "• Kill <目标id>                    — 击杀目标（Player/Enemy_0/0）\n"
	s += "• Skill <技能名> [目标id]          — 发动技能\n"
	s += "• Effect <效果名> <参数...> [目标] — 施加效果（damage/draw/discard/scry）\n"
	s += "• Status_on <状态名> <目标id> [层数] — 施加状态\n"
	s += "• Status_off <状态名> <目标id>     — 解除状态\n"
	s += "• Status_trigger <状态名> <目标id> — 触发状态的 PERIODIC\n"
	s += "\n\n"
	return s


## 技能说明 — 从 preload 列表加载
func _build_skill_list() -> String:
	var s := "[b]【技能说明】[/b]\n\n"
	for res in SKILL_RESOURCES:
		if res and res is Skill:
			var sk := res as Skill
			var id: String = sk.id if sk.id else "?"
			var display: String = sk.skill_name if sk.skill_name else "?"
			var desc: String = sk.description if sk.description else ""
			var pattern: String = _pattern_text(sk.pattern_type)
			var target: String = sk.get_target_type_key() if sk.has_method("get_target_type_key") else "?"
			s += "[color=yellow]%s[/color]（%s / 目标:%s）\n" % [display, pattern, target]
			s += "  ID: %s\n" % id
			if not desc.is_empty():
				s += "  %s\n" % desc
			s += "\n"
	s += "\n"
	return s


## 状态说明 — 从 preload 列表加载
func _build_status_list() -> String:
	var s := "[b]【状态说明】[/b]\n\n"
	for res in STATUS_RESOURCES:
		if res and res is StatusData:
			var sd := res as StatusData
			var id: String = sd.id if sd.id else "?"
			var display: String = sd.status_name if sd.status_name else "?"
			var desc: String = sd.description if sd.description else ""
			var stacks: String = "max=%d" % sd.max_stacks
			var disposition: String = _disposition_text(sd.disposition)
			var decay: String = "随释放者回合-1" if sd.decays_caster_turn else ("PERIODIC+tick_decay=%d" % sd.tick_decay)
			s += "[color=magenta]%s[/color]（%s / %s / %s）\n" % [display, disposition, stacks, decay]
			s += "  ID: %s\n" % id
			if not desc.is_empty():
				s += "  %s\n" % desc
			s += "\n"
	s += "\n"
	return s


## 卡牌说明 — 从 preload 列表加载
func _build_card_list() -> String:
	var s := "[b]【卡牌说明】[/b]\n\n"
	for res in CARD_RESOURCES:
		if res and res is CardData:
			var cd := res as CardData
			var id: String = cd.id if cd.id else "?"
			var display: String = cd.display_name if cd.display_name else "?"
			var desc: String = cd.description if cd.description else ""
			var suit: String = _suit_text(cd.suit)
			var rank: String = str(cd.rank)
			var ctype: String = _card_type_text(cd.card_type)
			s += "[color=green]%s[/color]（%s / 花色:%s / 点数:%s）\n" % [display, ctype, suit, rank]
			s += "  ID: %s\n" % id
			if not desc.is_empty():
				s += "  %s\n" % desc
			s += "\n"
	s += "\n"
	return s


# =========================================================
# 文本辅助
# =========================================================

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


func _disposition_text(d: int) -> String:
	match d:
		StatusData.Disposition.POSITIVE: return "正面"
		StatusData.Disposition.NEGATIVE: return "负面"
		StatusData.Disposition.NEUTRAL: return "中性"
		_: return "未知(%d)" % d


func _suit_text(s: int) -> String:
	match s:
		0: return "♠"
		1: return "♥"
		2: return "♣"
		3: return "♦"
		_: return "?"


func _card_type_text(c: int) -> String:
	match c:
		0: return "普通牌"
		1: return "持有型(J)"
		2: return "被动型(Q)"
		3: return "主动型(K)"
		4: return "大王"
		5: return "小王"
		_: return "未知(%d)" % c