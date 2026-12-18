extends Node

# =========================================================
# 塔罗抽牌视图 × ExplorationManager 集成测试 (Demo 1.4 P4)
# 验证：
#   - exploration.tscn 可加载，TarotDrawLayer 存在且为 IdleState
#   - 点击抽牌 → 进入 SelectingState（3 选项）
#   - 点击剧情牌 → ResolvingState → 广播 tarot_node_selected → 进入节点
# 用法：godot --headless --path . res://tests/test_tarot_draw_integration.tscn
# =========================================================

const RunStateScript := preload("res://Core/Run/run_state.gd")
const CharacterStatsScript := preload("res://Core/Character/character_stats.gd")
const Campaign := preload("res://Data/Campaigns/gate_of_boundary.tres")

var _failures := 0


func _ready() -> void:
	Log.d("[test_tarot_draw_integration] ====== START ======")
	_failures = 0

	var config = RunManager._build_run_config_from_campaign(Campaign)
	RunManager.character_stats = CharacterStatsScript.new()
	RunManager.character_stats.init_from_data(config.character_data)
	RunManager.run_state = RunStateScript.new()
	RunManager.run_state.init(config)

	var scene = load("res://Scenes/Exploration/exploration.tscn")
	_assert_true("exploration.tscn 可加载", scene != null)
	var inst = scene.instantiate()
	add_child(inst)
	await get_tree().process_frame
	await get_tree().process_frame

	var view = inst.get_node_or_null("TarotDrawLayer")
	_assert_true("TarotDrawLayer 存在", view != null)
	if view == null:
		_finish()
		return

	_assert_true("视图初始可见(AWAITING)", view.visible)
	var sm = view.get_node_or_null("TarotDrawStateMachine")
	_assert_true("状态机存在", sm != null)
	if sm != null:
		_assert_eq("初始状态 Idle", str(sm.current_state.name), "IdleState")

	# 等待自动抽牌 + 飞入动画完成（0.4s 延迟 + ~0.6s 动画）
	await get_tree().create_timer(1.4).timeout
	await get_tree().process_frame
	var ts = view.get_tarot_state()
	_assert_eq("自动抽牌后 3 选项", str(ts.get_choices().size()), "3")
	if sm != null:
		_assert_eq("进入 SelectingState", str(sm.current_state.name), "SelectingState")

	# 点击剧情牌 → 进入节点
	var priority: String = view.get_priority_choice_id()
	_assert_true("存在剧情优先牌", not priority.is_empty())
	view._on_candidate_clicked(priority)
	await get_tree().process_frame
	await get_tree().process_frame
	_assert_eq("路径 1 张", str(ts.path_slots.size()), "1")
	_assert_true("已进入节点(phase=IN_NODE)", RunManager.run_state.is_in_node())
	_assert_true("视图已隐藏", not view.visible)

	_finish()


func _finish() -> void:
	Log.d("[test_tarot_draw_integration] ====== END ======")
	if _failures > 0:
		Log.d("[test_tarot_draw_integration] FAIL: %d cases" % _failures)
		get_tree().quit(1)
	else:
		Log.d("[test_tarot_draw_integration] ALL PASS")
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
