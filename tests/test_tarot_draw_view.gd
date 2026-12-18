extends Node

# =========================================================
# 塔罗抽牌视图冒烟测试 (Demo 1.4 P3)
# 验证：
#   - tarot_draw_view.tscn 可实例化、UI 可构建
#   - enter_idle / begin_draw / refresh_candidate_view / apply_selection_to_path 无错误
# 用法：godot --headless --path . res://tests/test_tarot_draw_view.tscn
# =========================================================

const RunStateScript := preload("res://Core/Run/run_state.gd")
const CharacterStatsScript := preload("res://Core/Character/character_stats.gd")
const Campaign := preload("res://Data/Campaigns/gate_of_boundary.tres")

var _failures := 0


func _ready() -> void:
	Log.d("[test_tarot_draw_view] ====== START ======")
	_failures = 0

	# 构造一个活跃周目
	var config = RunManager._build_run_config_from_campaign(Campaign)
	RunManager.character_stats = CharacterStatsScript.new()
	RunManager.character_stats.init_from_data(config.character_data)
	RunManager.run_state = RunStateScript.new()
	RunManager.run_state.init(config)

	var scene = load("res://Scenes/Exploration/TarotDraw/tarot_draw_view.tscn")
	_assert_true("视图场景可加载", scene != null)
	var view = scene.instantiate()
	add_child(view)
	view.autostart_draw = false   # 手动驱动，避免自动抽牌干扰
	await get_tree().process_frame

	var system_hud_scene = load("res://Scenes/UI/system_hud.tscn")
	var system_hud = system_hud_scene.instantiate()
	add_child(system_hud)
	await get_tree().process_frame
	_assert_true("塔罗层低于系统 HUD 层（右上选项可见）", view.layer < system_hud.layer)
	system_hud.queue_free()

	view.enter_idle()
	await get_tree().process_frame
	_assert_true("视图可显示", view.visible)

	await view.begin_draw()
	view.refresh_candidate_view()
	var ts = view.get_tarot_state()
	_assert_eq("抽牌后 current_choices=3", str(ts.get_choices().size()), "3")

	var priority: String = view.get_priority_choice_id()
	_assert_true("存在优先剧情牌", not priority.is_empty())

	view.apply_selection_to_path(priority)
	_assert_eq("路径 1 张", str(ts.path_slots.size()), "1")
	_assert_eq("候选池 2 张", str(ts.candidate_pool.size()), "2")
	_assert_eq("新流程写入 current_card_id", ts.current_card_id, priority)
	_assert_true("新流程写入 deck_consuming", ts.deck_consuming.has(priority))
	_assert_true("新流程可取到当前塔罗牌", RunManager.get_current_tarot_card() != null)

	# 死神牌选中后可取到当前牌并启用奖励档案
	var death = view.find_card("stage1_death")
	_assert_true("死神牌有奖励档案", death != null and death.reward_profile != null)
	if death != null:
		var death_handle: String = ts.make_handle("stage1_death")
		ts.begin_resolve(death_handle)
		var current = RunManager.get_current_tarot_card()
		_assert_true("current_card_id 指向死神", current != null and current.card_id == "stage1_death")
		var reward_service = load("res://Core/Rewards/reward_service.gd")
		var bundle: Dictionary = reward_service.build_bundle(null, null, current, [], null)
		_assert_true("死神奖励走档案分组", (bundle.get("groups", []) as Array).size() > 0)

	# 二次抽牌：旧候选保留，只补 1 张新牌
	var prev_candidate: Array = ts.get_candidate_pool().duplicate()
	view.show_view()
	await view.begin_draw()
	var second_choices: Array = ts.get_choices()
	_assert_eq("二次抽仍 3 选项", str(second_choices.size()), "3")
	_assert_true("旧候选保留在选项前两位",
		second_choices.size() >= 2 and second_choices[0] == prev_candidate[0] and second_choices[1] == prev_candidate[1])
	_assert_true("新牌补在末位", second_choices.size() >= 3 and not prev_candidate.has(second_choices[2]))

	view.hide_view()
	_assert_true("视图可隐藏", not view.visible)

	Log.d("[test_tarot_draw_view] ====== END ======")
	if _failures > 0:
		Log.d("[test_tarot_draw_view] FAIL: %d cases" % _failures)
		get_tree().quit(1)
	else:
		Log.d("[test_tarot_draw_view] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _assert_eq(label: String, actual: Variant, expected: Variant) -> void:
	if str(actual) == str(expected):
		Log.d("  PASS %s" % label)
	else:
		_failures += 1
		Log.d("  FAIL %s: actual=%s expected=%s" % [label, str(actual), str(expected)])


func _assert_true(label: String, cond: bool) -> void:
	if cond:
		Log.d("  PASS %s" % label)
	else:
		_failures += 1
		Log.d("  FAIL %s (期望 true)" % label)
