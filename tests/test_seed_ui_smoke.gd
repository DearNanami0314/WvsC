extends Node

# =========================================================
# 种子 UI 冒烟测试 (Demo 1.4)
# 验证：主菜单剧本面板有种子输入；F1 菜单有种子显示与复制按钮
# 用法：godot --headless --path . res://tests/test_seed_ui_smoke.tscn
# =========================================================

var _failures := 0


func _ready() -> void:
	Log.d("[test_seed_ui_smoke] ====== START ======")
	_failures = 0

	# 主菜单
	var menu_scene = load("res://Scenes/UI/main_menu.tscn")
	_assert_true("main_menu.tscn 可加载", menu_scene != null)
	if menu_scene != null:
		var menu = menu_scene.instantiate()
		add_child(menu)
		await get_tree().process_frame
		var seed_input = menu.get_node_or_null("CampaignPanel/SeedRow/SeedInput")
		var rand_btn = menu.get_node_or_null("CampaignPanel/SeedRow/RandomSeedButton")
		_assert_true("主菜单有种子输入框", seed_input != null)
		_assert_true("主菜单有随机种子按钮", rand_btn != null)
		menu.queue_free()

	# F1 菜单
	var hud_scene = load("res://Scenes/UI/system_hud.tscn")
	_assert_true("system_hud.tscn 可加载", hud_scene != null)
	if hud_scene != null:
		var hud = hud_scene.instantiate()
		add_child(hud)
		await get_tree().process_frame
		_assert_true("F1 菜单有种子显示", hud.get_node_or_null("Root/SavePanel/Center/Panel/VBox/SeedLabel") != null)
		_assert_true("F1 菜单有复制种子按钮", hud.get_node_or_null("Root/SavePanel/Center/Panel/VBox/CopySeedButton") != null)
		hud.queue_free()

	Log.d("[test_seed_ui_smoke] ====== END ======")
	if _failures > 0:
		Log.d("[test_seed_ui_smoke] FAIL: %d cases" % _failures)
		get_tree().quit(1)
	else:
		Log.d("[test_seed_ui_smoke] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _assert_true(label: String, cond: bool) -> void:
	if cond:
		Log.d("  PASS %s" % label)
	else:
		_failures += 1
		Log.d("  FAIL %s (期望 true)" % label)
