extends Node

# =========================================================
# 详情系统回归测试 (Demo 1.9-P1)
# 覆盖：卡牌 / 角色状态 / 卡牌状态 Builder；全注册表详情完整性
# =========================================================

const CARD_DETAIL := preload("res://Core/Details/builders/card_detail_builder.gd")
const STATUS_DETAIL := preload("res://Core/Details/builders/status_detail_builder.gd")
const CARD_STATUS_DETAIL := preload("res://Core/Details/builders/card_status_detail_builder.gd")
const CARD_REGISTRY := preload("res://Generated/card_registry.gd")
const STATUS_REGISTRY := preload("res://Generated/status_registry.gd")
const CARD_STATUS_REGISTRY := preload("res://Generated/card_status_registry.gd")
const SKILL_REGISTRY := preload("res://Generated/skill_registry.gd")
const ENEMY_REGISTRY := preload("res://Generated/enemy_registry.gd")
const BUFF_REGISTRY := preload("res://Generated/battle_buff_registry.gd")
const CARD_TRANSFORM := preload("res://Core/Cards/card_transform.gd")
const SPADES_A := preload("res://Data/Cards/spades_a.tres")
const ENEMY_DETAIL := preload("res://Core/Details/builders/enemy_detail_builder.gd")
const TRAIT_DETAIL := preload("res://Core/Details/builders/trait_detail_builder.gd")
const SKILL_DETAIL := preload("res://Core/Details/builders/skill_detail_builder.gd")
const TIME_DETAIL := preload("res://Core/Details/builders/time_axis_token_detail_builder.gd")
const COMPANION_DETAIL := preload("res://Core/Details/builders/companion_detail_builder.gd")
const ENV_DETAIL := preload("res://Core/Details/builders/environment_detail_builder.gd")
const BUFF_DETAIL := preload("res://Core/Details/builders/buff_detail_builder.gd")
const TAROT_DETAIL := preload("res://Core/Details/builders/tarot_detail_builder.gd")
const REWARD_DETAIL := preload("res://Core/Details/builders/reward_detail_builder.gd")
const ENCYCLOPEDIA := preload("res://Core/Details/encyclopedia_service.gd")
const TERM_LINKER := preload("res://Core/Details/term_linker.gd")
const COMPANION_SERVICE := preload("res://Core/Companions/companion_service.gd")
const TAROT_DEVIL := preload("res://Data/Tarot/stage1_abyss_whispers/cards/card_devil.tres")

var _failures := 0


func _ready() -> void:
	Log.d("[test_details] ====== START ======")
	_test_card()
	_test_status()
	_test_card_status()
	_test_registry_audit()
	_test_p2_builders()
	_test_service_present()
	await _test_ui_attach()
	await _test_hover_and_pin()
	await _test_encyclopedia()

	Log.d("[test_details] ====== END ======")
	if _failures > 0:
		Log.d("[test_details] FAIL: %d case(s)" % _failures)
		get_tree().quit(1)
		return
	Log.d("[test_details] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


# =========================================================
# 卡牌
# =========================================================

func _test_card() -> void:
	var p = CARD_DETAIL.build(SPADES_A)
	_assert_true("普通卡有标题", not str(p.title).is_empty())
	_assert_true("普通卡有描述兜底", not str(p.description).is_empty())
	_assert_true("普通卡有属性行", p.stats.size() >= 4)

	var inst := CardInstance.from_template(SPADES_A)
	inst.instance_id = "test_card_1"
	var painful = CARD_STATUS_REGISTRY.get_entry("painful")
	var st := CardStatusInstance.new()
	st.data = painful
	st.duration = CARD_TRANSFORM.Duration.UNTIL_DISCARD
	st.stacks = 1
	inst.apply_card_status(st)

	var p2 = CARD_DETAIL.build(inst)
	_assert_true("卡牌状态进入卡牌详情", _has_section(p2, "卡牌状态"))
	_assert_true("变牌/状态实例有 ID 尾部", str(p2.footer).contains("test_card_1"))


# =========================================================
# 角色状态
# =========================================================

func _test_status() -> void:
	var data = STATUS_REGISTRY.get_entry("poison")
	_assert_true("中毒状态存在", data != null)
	if data == null:
		return
	var st = data.create_instance(3, 2)
	var p = STATUS_DETAIL.build(null, "poison", st)
	_assert_eq("状态标题", str(p.title), "中毒")
	_assert_eq("状态层数", _stat_value(p, "层数"), "3")
	_assert_eq("状态剩余回合", _stat_value(p, "持续时间"), "剩余 2 回合")
	_assert_true("状态有规则段", _has_section(p, "规则"))

	var p_block = STATUS_DETAIL.build(null, "block", null, 5)
	_assert_eq("护甲标题", str(p_block.title), "护甲")
	_assert_eq("护甲数值", _stat_value(p_block, "当前护甲"), "5")


# =========================================================
# 卡牌状态
# =========================================================

func _test_card_status() -> void:
	var data = CARD_STATUS_REGISTRY.get_entry("painful")
	_assert_true("刺痛卡牌状态存在", data != null)
	if data == null:
		return
	var p = CARD_STATUS_DETAIL.build_for_data(data)
	_assert_eq("卡牌状态标题", str(p.title), "刺痛")
	_assert_true("卡牌状态有描述", not str(p.description).is_empty())
	_assert_true("卡牌状态有触发器段", _has_section(p, "触发器"))

	var card := CardInstance.from_template(SPADES_A)
	var st := CardStatusInstance.new()
	st.data = data
	st.duration = CARD_TRANSFORM.Duration.UNTIL_DISCARD
	st.stacks = 1
	card.apply_card_status(st)
	var p2 = CARD_STATUS_DETAIL.build(card)
	_assert_eq("卡牌上的状态数", _stat_value(p2, "状态数"), "1")


# =========================================================
# 全注册表审计
# =========================================================

func _test_registry_audit() -> void:
	var missing_cards: Array[String] = []
	for id in CARD_REGISTRY.all_entries().keys():
		var p = CARD_DETAIL.build(CARD_REGISTRY.get_entry(str(id)))
		if p == null or str(p.title).strip_edges().is_empty():
			missing_cards.append(str(id))
	_assert_eq("所有卡牌可生成详情", str(missing_cards), "[]")

	var missing_statuses: Array[String] = []
	for id in STATUS_REGISTRY.all_entries().keys():
		var data = STATUS_REGISTRY.get_entry(str(id))
		if data == null:
			continue
		var p = STATUS_DETAIL.build(null, str(id), data.create_instance(1, -1))
		if p == null or str(p.title).strip_edges().is_empty():
			missing_statuses.append(str(id))
	_assert_eq("所有状态可生成详情", str(missing_statuses), "[]")

	var missing_card_statuses: Array[String] = []
	for id in CARD_STATUS_REGISTRY.all_entries().keys():
		var p = CARD_STATUS_DETAIL.build_for_data(CARD_STATUS_REGISTRY.get_entry(str(id)))
		if p == null or str(p.title).strip_edges().is_empty():
			missing_card_statuses.append(str(id))
	_assert_eq("所有卡牌状态可生成详情", str(missing_card_statuses), "[]")


# =========================================================
# P2 Builders
# =========================================================

func _test_p2_builders() -> void:
	var enemy_data = ENEMY_REGISTRY.get_entry("boss_tentacle")
	var trait_payload = TRAIT_DETAIL.build_all(enemy_data)
	_assert_eq("怪物词条标题", str(trait_payload.title), "怪物词条")
	_assert_true("怪物词条有分段", trait_payload.sections.size() > 0)

	var enemy_node := Node.new()
	enemy_node.name = "Enemy_0"
	add_child(enemy_node)
	var ctrl = EnemyController.new()
	ctrl.name = "EnemyController"
	enemy_node.add_child(ctrl)
	ctrl.set("_data", enemy_data)
	ctrl.set("_enemy_index", 0)
	ctrl.set("time_bar_active", true)
	ctrl.set("time_bar_position", 5)
	ctrl.set("time_bar_start", 12)
	ctrl.set("time_bar_skill_id", "boss_mind_blast")

	var enemy_payload = ENEMY_DETAIL.build(enemy_node)
	_assert_eq("怪物详情标题", str(enemy_payload.title), "千面之魔触须")
	_assert_true("怪物详情有词条段", _has_section(enemy_payload, "词条"))
	_assert_true("怪物详情有时间轴段", _has_section(enemy_payload, "时间轴"))

	var time_payload = TIME_DETAIL.build(ctrl)
	_assert_eq("时间轴详情标题", str(time_payload.title), "混沌因子")
	_assert_eq("时间轴位置", _stat_value(time_payload, "当前位置"), "5 / 12")

	var skill_payload = SKILL_DETAIL.build(SKILL_REGISTRY.get_entry("bulwark"))
	_assert_eq("技能详情标题", str(skill_payload.title), "壁垒")
	_assert_true("技能详情有槽位", not _stat_value(skill_payload, "槽位").is_empty())

	var companion_payload = COMPANION_DETAIL.build_data(COMPANION_SERVICE.get_data("village_guard"))
	_assert_eq("随从详情标题", str(companion_payload.title), "村民护卫")

	var env_payload = ENV_DETAIL.build("serenity", EnvironmentData.Kind.WEATHER, -1)
	_assert_eq("环境详情标题", str(env_payload.title), "宁静")
	_assert_eq("环境详情类型", _stat_value(env_payload, "类型"), "天气")

	var buff_payload = BUFF_DETAIL.build(BUFF_REGISTRY.get_entry("flame_blessing"), 2)
	_assert_eq("BUFF 详情标题", str(buff_payload.title), "火焰祝福")
	_assert_eq("BUFF 剩余场数", _stat_value(buff_payload, "当前剩余"), "2 场")

	var tarot_payload = TAROT_DETAIL.build(TAROT_DEVIL)
	_assert_eq("塔罗详情标题", str(tarot_payload.title), "恶魔")
	_assert_true("塔罗详情有奖励档案", _has_section(tarot_payload, "战斗奖励档案"))

	var reward_payload = REWARD_DETAIL.build_fixed({
		"gold": 10,
		"cards": [SPADES_A],
		"skills": [SKILL_REGISTRY.get_entry("bulwark")],
		"buffs": [BUFF_REGISTRY.get_entry("flame_blessing")],
	})
	_assert_eq("固定奖励标题", str(reward_payload.title), "固定奖励")
	_assert_true("固定奖励含卡牌段", _has_section(reward_payload, "卡牌"))

	enemy_node.queue_free()


# =========================================================
# Service
# =========================================================

func _test_service_present() -> void:
	var service = get_node_or_null("/root/DetailService")
	_assert_true("DetailService 已注册", service != null)
	if service != null:
		_assert_true("详情面板初始隐藏", not bool(service.call("is_open")))
		_assert_true("详情面板初始未固定", not bool(service.call("is_pinned")))


## CardUI 必须挂上详情触发器
func _test_ui_attach() -> void:
	var scene = load("res://Scenes/CardUI/card_ui.tscn")
	if scene == null:
		_assert_true("CardUI 场景可加载", false)
		return
	var ui = scene.instantiate()
	add_child(ui)
	ui.card_data = SPADES_A
	await get_tree().process_frame
	_assert_true("CardUI 已绑定详情悬停", ui.has_meta("_detail_hover_attached"))
	ui.queue_free()


## 0.5s 简版 → Tab 固定 → Esc/close 关闭
func _test_hover_and_pin() -> void:
	var service = get_node_or_null("/root/DetailService")
	if service == null:
		_assert_true("详情服务悬停测试", false)
		return

	var control := Control.new()
	control.size = Vector2(40, 40)
	add_child(control)
	var payload = CARD_DETAIL.build(SPADES_A)
	service.call("request", control, func(): return payload)
	await get_tree().create_timer(0.7).timeout
	_assert_true("0.5s 后显示简版", bool(service.call("is_open")))
	_assert_true("Tab 固定成功", bool(service.call("pin_current")))
	_assert_true("进入固定状态", bool(service.call("is_pinned")))
	var panel = service.get("_panel")
	_assert_true("详情面板有尺寸", panel != null and panel.size.x >= 300 and panel.size.y > 0)
	var stats = service.get("_stats")
	_assert_true("详情属性已渲染", stats != null and stats.get_child_count() > 0)
	service.call("close")
	_assert_true("关闭后隐藏", not bool(service.call("is_open")))
	control.queue_free()


## 百科：目录 / 文章 / 术语自动链接 / 帮助三页
func _test_encyclopedia() -> void:
	var index := ENCYCLOPEDIA.index_bbcode()
	_assert_true("百科目录含概念", index.contains("encyclopedia://concept/pattern"))
	_assert_true("百科目录含状态", index.contains("encyclopedia://status/poison"))
	_assert_true("百科目录含词条", index.contains("encyclopedia://trait/tough"))

	var concept_article := ENCYCLOPEDIA.article_bbcode("encyclopedia://concept/pattern")
	_assert_true("概念文章有标题", concept_article.contains("牌型"))
	var status_article := ENCYCLOPEDIA.article_bbcode("encyclopedia://status/poison")
	_assert_true("状态文章有标题", status_article.contains("中毒"))
	var trait_article := ENCYCLOPEDIA.article_bbcode("encyclopedia://trait/tough")
	_assert_true("词条文章有标题", trait_article.contains("强韧"))

	var linked := TERM_LINKER.link_plain("中毒会让你持续掉血。")
	_assert_true("术语自动加链接", linked.contains("encyclopedia://status/poison"))

	var scene = load("res://Scenes/UI/help_panel.tscn")
	if scene == null:
		_assert_true("帮助面板可加载", false)
		return
	var help = scene.instantiate()
	add_child(help)
	await get_tree().process_frame
	var tabs = help.get("tabs")
	_assert_eq("帮助三个页签", str(tabs.tab_count), "3")
	help.call("show_encyclopedia", "encyclopedia://status/poison")
	var help_content = help.get("content")
	_assert_true("帮助百科文章可显示", help_content.text.contains("中毒"))
	help_content.meta_clicked.emit("encyclopedia://concept/pattern")
	await get_tree().process_frame
	_assert_true("帮助内术语跳转", help_content.text.contains("牌型"))
	help.queue_free()


# =========================================================
# 辅助
# =========================================================

func _has_section(payload, title: String) -> bool:
	for section in payload.sections:
		if str(section.get("title", "")) == title:
			return true
	return false


func _stat_value(payload, label: String) -> String:
	for row in payload.stats:
		if str(row.get("label", "")) == label:
			return str(row.get("value", ""))
	return ""


# =========================================================
# 断言
# =========================================================

func _assert_true(label: String, cond: bool) -> void:
	if cond:
		Log.d("  PASS %s" % label)
	else:
		_failures += 1
		Log.d("  FAIL %s (期望 true)" % label)


func _assert_eq(label: String, actual: Variant, expected: Variant) -> void:
	if str(actual) == str(expected):
		Log.d("  PASS %s" % label)
	else:
		_failures += 1
		Log.d("  FAIL %s: actual=%s expected=%s" % [label, str(actual), str(expected)])
