class_name HelpPanel
extends CanvasLayer

# =========================================================
# 帮助面板 UI (Demo 1.9-P4)
# 三页：基本概念 / 操作指南 / 百科
# 术语用 [b][url=encyclopedia://...] 链接；点击跳到百科文章
# =========================================================

const ENCYCLOPEDIA := preload("res://Core/Details/encyclopedia_service.gd")

@onready var root: Control = $Root
@onready var bg: ColorRect = %BG
@onready var tabs: TabBar = %Tabs
@onready var content: RichTextLabel = %Content
@onready var close_button: Button = %CloseButton

var _is_visible: bool = false
var _tab_index: int = 0
var _current_uri: String = ""


func _ready() -> void:
	layer = 100
	root.visible = false
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	close_button.pressed.connect(_on_close_pressed)
	if tabs.tab_count == 0:
		tabs.add_tab("基本概念")
		tabs.add_tab("操作指南")
		tabs.add_tab("百科")
	tabs.tab_changed.connect(_on_tab_changed)
	content.meta_clicked.connect(_on_meta_clicked)
	content.meta_underlined = true
	_build_current()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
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
	if v:
		_build_current()


func _on_close_pressed() -> void:
	_set_visible(false)


func _on_tab_changed(tab: int) -> void:
	_tab_index = tab
	_current_uri = ""
	_build_current()


func _on_meta_clicked(meta: String) -> void:
	if meta.begins_with("encyclopedia://"):
		show_encyclopedia(meta)


## 由详情面板固定态点击术语后调用；也可被其他系统直接打开百科
func show_encyclopedia(uri: String) -> void:
	_current_uri = uri
	_tab_index = 2
	_set_visible(true)
	tabs.current_tab = 2
	content.text = ENCYCLOPEDIA.article_bbcode(uri)


func _build_current() -> void:
	match _tab_index:
		1:
			content.text = _build_operation_guide()
		2:
			if _current_uri.is_empty():
				content.text = ENCYCLOPEDIA.index_bbcode()
			else:
				content.text = ENCYCLOPEDIA.article_bbcode(_current_uri)
		_:
			content.text = _build_basic_concepts()


# =========================================================
# 基本概念
# =========================================================

func _build_basic_concepts() -> String:
	var L := ENCYCLOPEDIA
	var s := "[b][font_size=26]基本概念[/font_size][/b]\n\n"

	s += "[b]牌与牌型[/b]\n"
	s += "· %s：由打出的牌组成的组合，决定触发哪个技能槽位。\n" % L.link("concept", "pattern", "牌型")
	s += "· %s：一张牌单独打出，不限制次数。\n" % L.link("concept", "single", "单张")
	s += "· %s：对子及以上，每回合默认只能打出一次。\n" % L.link("concept", "pattern_limit", "非单张牌型")
	s += "· %s：技能与牌型/花色的绑定位置，获得新技能会替换该槽位。\n" % L.link("concept", "skill_slot", "技能槽位")
	s += "\n"

	s += "[b]战斗资源[/b]\n"
	s += "· %s：本作的受伤/治疗主要作用于牌堆，而不是传统 HP。\n" % L.link("concept", "deck_life", "牌堆即生命")
	s += "· %s：优先吸收伤害的战斗资源。\n" % L.link("concept", "armor", "护甲")
	s += "· %s：每层使造成的伤害 +1。\n" % L.link("status", "strength", "力量")
	s += "· %s：受到伤害提高 50%%。\n" % L.link("status", "vulnerable", "易伤")
	s += "\n"

	s += "[b]怪物与时间[/b]\n"
	s += "· %s：怪物每回合从自己的怪物牌堆抽牌的数量。\n" % L.link("concept", "might", "威势")
	s += "· %s：带混沌因子的怪物共享的 12 格进度轴。\n" % L.link("concept", "time_axis", "时间轴")
	s += "· %s：时间轴上的怪物会按自己的起点推进。\n" % L.link("trait", "chaos_factor", "混沌因子")
	s += "\n"

	s += "[b]伤害交互[/b]\n"
	s += "· %s：按伤害类型生效的三种通用交互。\n" % L.link("concept", "damage_interaction", "弱点/抗力/免疫")
	s += "· %s：受到指定类型伤害时额外增加伤害。\n" % L.link("status", "weakness", "弱点")
	s += "· %s：受到指定类型伤害时减少伤害。\n" % L.link("status", "resistance", "抗力")
	s += "· %s：完全免疫指定类型伤害。\n" % L.link("status", "immunity", "免疫")
	s += "\n"

	s += "[b]卡牌与单位[/b]\n"
	s += "· %s：挂在单张牌上的状态，例如封印、刺痛、脆弱。\n" % L.link("concept", "card_status", "卡牌状态")
	s += "· %s：受伤/回收减半，抽到时额外弃牌。\n" % L.link("concept", "corruption", "污染")
	s += "· %s：玩家侧静态单位，回合末执行固定效果。\n" % L.link("concept", "companion", "随从")
	s += "· %s：驱动探索流程的牌。\n" % L.link("concept", "tarot", "塔罗")
	s += "\n"
	s += "[color=#7f94a8]点击带下划线的术语可打开百科条目。[/color]\n"
	return s


# =========================================================
# 操作指南
# =========================================================

func _build_operation_guide() -> String:
	var L := ENCYCLOPEDIA
	var s := "[b][font_size=26]操作指南[/font_size][/b]\n\n"

	s += "[b]战斗阶段[/b]\n"
	s += "· 玩家回合：摸牌 → 出牌 → 弃牌 → 结束\n"
	s += "· 敌方回合：所有敌人依次行动\n"
	s += "\n"

	s += "[b]出牌规则[/b]\n"
	s += "· %s：任意一张牌，每回合不限次数。\n" % L.link("concept", "single", "单张")
	s += "· %s：对子/顺子/同花/三条/葫芦/四条，每回合各 1 次。\n" % L.link("concept", "pattern_limit", "非单张牌型")
	s += "· K 牌：单独打出时可右键切换「特殊技能 / 通用花色单张」。\n"
	s += "· 技能会替换%s中对应的技能。\n" % L.link("concept", "skill_slot", "技能槽位")
	s += "\n"

	s += "[b]快捷键[/b]\n"
	s += "· Enter / F2：打开/关闭日志面板（日志内 Tab 切换简略/详细）\n"
	s += "· F3：打开/关闭本帮助面板\n"
	s += "· S：理牌（按点数+花色排序手牌）\n"
	s += "· ESC：关闭当前打开的覆盖层\n"
	s += "· 右键 SkillToken：K 牌单独打出时切换特殊/通用技能\n"
	s += "\n"

	s += "[b]详情面板[/b]\n"
	s += "· 悬停卡牌/状态/技能/怪物/词条等图标：0.5 秒简版，2 秒完整版。\n"
	s += "· Tab：固定详情；Esc：取消固定并关闭。\n"
	s += "· 固定后，点击详情里的高亮术语可跳转到百科。\n"
	s += "\n"

	s += "[b]日志指令[/b]\n"
	s += "· Kill <目标id>                    — 击杀目标（Player/Enemy_0/0）\n"
	s += "· Skill <技能名> [目标id]          — 发动技能\n"
	s += "· Effect <效果名> <参数...> [目标] — 施加效果\n"
	s += "· Status_on <状态名> <目标id> [层数] — 施加状态\n"
	s += "· Status_off <状态名> <目标id>     — 解除状态\n"
	s += "· Status_trigger <状态名> <目标id> — 触发 PERIODIC\n"
	s += "\n"
	s += "[color=#7f94a8]点击带下划线的术语可打开百科条目。[/color]\n"
	return s
