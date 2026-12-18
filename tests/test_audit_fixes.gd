extends Node

# =========================================================
# 审计修复回归测试
# 覆盖：探索外伤害保底 1 HP、5 敌人全局上限、伤害统计、未知卡牌读档告警
# =========================================================

const CHARACTER_STATS := preload("res://Core/Character/character_stats.gd")
const MERLIN := preload("res://Data/merlin.tres")
const ENEMY_REGISTRY := preload("res://Generated/enemy_registry.gd")
const BATTLE_SCENE := preload("res://Battle/battle.tscn")
const SUMMON_EFFECT := preload("res://Core/Effects/summon_enemy_effect.gd")
const TERM_LINKER := preload("res://Core/Details/term_linker.gd")
const CONDITION_EVALUATOR := preload("res://Core/Effects/condition_evaluator.gd")
const CARD_DETAIL := preload("res://Core/Details/builders/card_detail_builder.gd")
const SPADES_A := preload("res://Data/Cards/spades_a.tres")

var _failures := 0


class FakeFullBattle extends Node:
	var spawn_calls: Array = []

	func has_free_enemy_slot() -> bool:
		return false

	func spawn_enemy_by_id(enemy_id: String, _summoner = null):
		spawn_calls.append(enemy_id)
		return null


func _ready() -> void:
	Log.d("[test_audit_fixes] ====== START ======")

	# 探索外伤害最低保留 1 HP
	var cs = CHARACTER_STATS.new()
	cs.init_from_data(MERLIN)
	cs.take_damage_outside_combat(9999)
	_assert_eq("探索外伤害保底 1 HP", str(cs.current_hp), "1")

	# 未知卡牌读档不崩溃
	var saved := cs.export_save()
	saved["draw_pile"] = [{"base_id": "__missing_card__", "id": "__missing_card__"}]
	saved["discard_pile"] = []
	saved["destroyed_pile"] = []
	var cs2 = CHARACTER_STATS.new()
	cs2.init_from_data(MERLIN)
	cs2.load_from_save(saved)
	_assert_eq("未知卡牌跳过不崩溃", str(cs2.draw_pile.size()), "0")

	# 满位召唤效果跳过
	var fake := FakeFullBattle.new()
	add_child(fake)
	var summon = SUMMON_EFFECT.new()
	summon.setup({"enemy_id": "strangler_puppet"})
	summon.execute({"battle_controller": fake, "enemy_controller": null})
	_assert_eq("满位召唤效果跳过（无 require_free_slot 也跳过）", str(fake.spawn_calls.size()), "0")
	fake.free()

	# 5 敌人全局上限 + 伤害统计
	_assert_eq("全局敌人上限=5", str(BattleConfig.MAX_ENEMIES), "5")
	var cfg := BattleConfig.new()
	cfg.battle_id = "cap_test"
	cfg.display_name = "上限测试"
	cfg.can_flee = false
	var enemy = ENEMY_REGISTRY.get_entry("strangler_puppet")
	for _i in range(7):
		cfg.enemies.append(enemy)
	var inst = BATTLE_SCENE.instantiate()
	inst.battle_config = cfg
	add_child(inst)
	await get_tree().process_frame
	await get_tree().process_frame
	_assert_eq("初始敌人超过 5 时截断为 5", str(inst.get_enemy_controllers().size()), "5")
	_assert_true("5 人满场无空位", not inst.has_free_enemy_slot())
	var spawned = inst.spawn_enemy_by_id("strangler_puppet")
	_assert_true("满 5 后 spawn_enemy_by_id 被跳过", spawned == null)
	_assert_eq("跳过召唤后仍为 5", str(inst.get_enemy_controllers().size()), "5")

	inst._on_damage_dealt_stat("player", "Enemy_0", 10, 7, "slash")
	inst._on_damage_dealt_stat("enemy", String(inst.player_controller.name), 5, 5, "slash")
	_assert_eq("战斗伤害统计-造成", str(inst._battle_damage_dealt), "7")
	_assert_eq("战斗伤害统计-受到", str(inst._battle_damage_taken), "5")

	inst.queue_free()
	await get_tree().process_frame

	# CSV JSON 校验
	var bad_parse: Dictionary = CsvImporter._parse_json_strict("{bad")
	_assert_true("坏 JSON 解析失败", not bad_parse.ok)
	var report := {"errors": []}
	CsvImporter._validate_row({"traits": "{bad"}, ["traits"], {}, {"traits": {"mode": "json"}}, "t.csv", 2, report)
	_assert_true("主表 JSON 列坏值报错", not (report.errors as Array).is_empty())
	var report_ok := {"errors": []}
	CsvImporter._validate_row({"traits": "[{\"id\":\"tough\"}]"}, ["traits"], {}, {"traits": {"mode": "json"}}, "t.csv", 2, report_ok)
	_assert_true("主表合法 JSON 不报错", (report_ok.errors as Array).is_empty())

	# 详情 BBCode 转义 + 固定刷新相同 payload 不重建
	var escaped: String = TERM_LINKER.link_plain("[b]文本")
	_assert_true("详情转义原始 [ 为 [lb]", escaped.contains("[lb]b]") and not escaped.begins_with("[b]"))
	var svc = get_node_or_null("/root/DetailService")
	if svc != null:
		var payload = CARD_DETAIL.build(SPADES_A)
		svc._show(payload, true)
		var first_child = svc._stats.get_child(0) if svc._stats.get_child_count() > 0 else null
		svc._show(payload, true)
		var second_child = svc._stats.get_child(0) if svc._stats.get_child_count() > 0 else null
		_assert_true("相同 payload 刷新跳过重建", first_child != null and first_child == second_child)
		svc.close()

	# 条件表达式缓存重复求值
	var r1: Dictionary = CONDITION_EVALUATOR.evaluate_value("1 + 2", {})
	var r2: Dictionary = CONDITION_EVALUATOR.evaluate_value("1 + 2", {})
	_assert_eq("条件表达式缓存后结果一致", "%s/%s" % [str(r1.get("value")), str(r2.get("value"))], "3/3")

	Log.d("[test_audit_fixes] ====== END ======")
	if _failures > 0:
		Log.d("[test_audit_fixes] FAIL: %d case(s)" % _failures)
		get_tree().quit(1)
		return
	Log.d("[test_audit_fixes] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _assert_eq(label: String, actual: Variant, expected: Variant) -> void:
	if str(actual) == str(expected):
		Log.d("  PASS %s" % label)
		return
	Log.d("  FAIL %s: expected=%s, actual=%s" % [label, str(expected), str(actual)])
	_failures += 1


func _assert_true(label: String, cond: bool) -> void:
	if cond:
		Log.d("  PASS %s" % label)
		return
	Log.d("  FAIL %s (期望 true)" % label)
	_failures += 1
