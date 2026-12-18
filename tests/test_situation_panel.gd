extends Node

# =========================================================
# Demo 1.7.2 — 情况面板实时刷新回归测试
# 验证：
#   - 购买技能后，面板打开时实时更新技能列表
#   - 持有效果牌新增/销毁后，面板实时更新
# =========================================================

const SkillLibraryScript := preload("res://Core/Skills/skill_registry.gd")

var _failures := 0


func _ready() -> void:
	Log.d("[test_situation_panel] ====== START ======")
	_failures = 0

	var old_stats = RunManager.character_stats
	var cs := CharacterStats.new()
	cs.init_from_data(load("res://Data/merlin.tres") as CharacterData)
	RunManager.character_stats = cs

	var scene = load("res://Scenes/UI/situation_panel.tscn")
	_assert_true("情况面板可加载", scene != null)
	if scene == null:
		RunManager.character_stats = old_stats
		_finish()
		return

	var panel = scene.instantiate()
	add_child(panel)
	await get_tree().process_frame

	panel.toggle()
	var content = panel.get_node("Root/CenterContainer/Panel/VBox/ContentScroll/Content")
	_assert_true("面板显示初始技能", _content_text(content).contains("元素调和"))

	# 购买技能 → 实时刷新
	var swift = SkillLibraryScript.get_skill_by_id("swift_strike")
	_assert_true("迅击可加载", swift != null)
	cs.set_skill_slot("PAIR", swift)
	await get_tree().process_frame
	_assert_true("购买技能后实时显示迅击", _content_text(content).contains("迅击"))

	# 持有效果牌新增 → 实时刷新
	var bulwark = CardInstance.from_template(DeckFactory.get_card_by_id("diamonds_j_bulwark"))
	_assert_true("铁壁可实例化", bulwark != null)
	if bulwark != null:
		cs.draw_pile.append(bulwark)
		Events.deck_count_changed.emit(cs.draw_pile.size(), cs.discard_pile.size())
		await get_tree().process_frame
		_assert_true("新增持有型牌后实时显示", _content_text(content).contains("铁壁"))

		# 持有效果牌销毁 → 实时移除
		cs.draw_pile.erase(bulwark)
		Events.card_destroyed.emit(bulwark)
		await get_tree().process_frame
		_assert_true("销毁持有型牌后实时移除", not _content_text(content).contains("铁壁"))

	panel.queue_free()
	RunManager.character_stats = old_stats
	_finish()


func _finish() -> void:
	Log.d("[test_situation_panel] ====== END ======")
	if _failures > 0:
		Log.d("[test_situation_panel] FAIL: %d cases" % _failures)
		get_tree().quit(1)
	else:
		Log.d("[test_situation_panel] ALL PASS")
		preload("res://Core/Debug/headless_exit.gd").success()


func _content_text(node: Node) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for child in node.get_children():
		if child is Label:
			parts.append(child.text)
		elif child is Control:
			parts.append(_content_text(child))
	return "\n".join(parts)


func _assert_true(label: String, cond: bool) -> void:
	if cond:
		Log.d("  PASS %s" % label)
		return
	_failures += 1
	Log.d("  FAIL %s (期望 true)" % label)
