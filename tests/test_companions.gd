extends Node

# =========================================================
# 随从系统回归测试 (Demo 1.8-P5)
# 覆盖：数据、获取上限、激活、存读档、回合末效果、战斗立绘
# =========================================================

const COMPANION_SERVICE := preload("res://Core/Companions/companion_service.gd")
const MERLIN := preload("res://Data/merlin.tres")
const BLOCK_COMPONENT_SCRIPT := preload("res://Core/Components/block_component.gd")
const ENEMY_LIFE_SCRIPT := preload("res://Core/Components/enemy_life_component.gd")
const PLAYER_CHARACTER_SCENE := preload("res://Battle/player_character.tscn")

var _failures := 0
var _changed_count := 0


class StubCommandContext:
	extends Node
	var character_stats = null


func _ready() -> void:
	Log.d("[test_companions] ====== START ======")
	_test_data()
	_test_grant()
	_test_grant_effect()
	_test_save_load()
	await _test_turn_end_block()
	await _test_turn_end_damage()
	_test_view()
	await _test_battle_integration()

	Log.d("[test_companions] ====== END ======")
	if _failures > 0:
		Log.d("[test_companions] FAIL: %d case(s)" % _failures)
		get_tree().quit(1)
		return
	Log.d("[test_companions] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


# =========================================================
# 数据
# =========================================================

func _test_data() -> void:
	var guard = COMPANION_SERVICE.get_data("village_guard")
	_assert_true("村民护卫数据存在", guard != null)
	if guard != null:
		_assert_eq("村民护卫目标", str(guard.target), "player")
		_assert_eq("村民护卫效果数", str(guard.create_effects().size()), "1")

	var hound = COMPANION_SERVICE.get_data("hunting_hound")
	_assert_true("猎犬数据存在", hound != null)
	if hound != null:
		_assert_eq("猎犬目标", str(hound.target), "single_enemy")
		_assert_eq("猎犬效果数", str(hound.create_effects().size()), "1")


# =========================================================
# 获取 / 上限
# =========================================================

func _test_grant() -> void:
	var stats := _new_stats()
	_changed_count = 0
	Events.companion_changed.connect(_on_companion_changed)

	var first := COMPANION_SERVICE.grant(stats, "village_guard")
	_assert_true("获得第一个随从", bool(first.get("ok", false)))
	_assert_eq("随从进入列表", str(stats.companions.size()), "1")
	_assert_eq("自动激活", COMPANION_SERVICE.get_active_id(stats), "village_guard")
	_assert_eq("获得时发出信号", str(_changed_count), "1")

	var second := COMPANION_SERVICE.grant(stats, "hunting_hound")
	_assert_true("默认上限 1：第二个失败", not bool(second.get("ok", false)))
	_assert_eq("仍然只有一个随从", str(stats.companions.size()), "1")

	var duplicate := COMPANION_SERVICE.grant(stats, "village_guard")
	_assert_true("重复获得失败", not bool(duplicate.get("ok", false)))

	Events.companion_changed.disconnect(_on_companion_changed)


# =========================================================
# 获取效果 / 控制台
# =========================================================

func _test_grant_effect() -> void:
	var stats := _new_stats()
	var effect = load("res://Core/Effects/grant_companion_effect.gd").new()
	effect.setup({"companion_id": "village_guard"})
	effect.execute({"character_stats": stats})
	_assert_true("grant_companion 效果获得随从", stats.has_companion("village_guard"))

	var stats2 := _new_stats()
	var ctx := StubCommandContext.new()
	ctx.character_stats = stats2
	var result := CommandProcessor.execute("Companion hunting_hound", ctx)
	_assert_true("控制台 Companion 指令成功", stats2.has_companion("hunting_hound"))
	_assert_true("控制台返回获得信息", result.contains("猎犬"))
	ctx.free()


# =========================================================
# 存档
# =========================================================

func _test_save_load() -> void:
	var stats := _new_stats()
	COMPANION_SERVICE.grant(stats, "village_guard")

	var loaded := CharacterStats.new()
	loaded.init_from_data(MERLIN)
	loaded.load_from_save(stats.export_save())
	_assert_eq("存档恢复随从列表", str(loaded.companions.size()), "1")
	_assert_eq("存档恢复出战随从", COMPANION_SERVICE.get_active_id(loaded), "village_guard")


# =========================================================
# 回合末效果
# =========================================================

func _test_turn_end_block() -> void:
	var stats := _new_stats()
	COMPANION_SERVICE.grant(stats, "village_guard")

	var player := Node.new()
	player.name = "Merlin"
	add_child(player)
	var block = BLOCK_COMPONENT_SCRIPT.new()
	block.name = "BlockComponent"
	player.add_child(block)

	var context := {
		"player_controller": player,
		"character_stats": stats,
		"targets": [player],
	}
	var count: int = await COMPANION_SERVICE.execute_turn_end(stats, context)
	_assert_eq("村民护卫执行 1 个效果", str(count), "1")
	_assert_eq("村民护卫给予护甲", str(block.current_block), "4")

	player.queue_free()


func _test_turn_end_damage() -> void:
	var stats := _new_stats()
	COMPANION_SERVICE.grant(stats, "hunting_hound")

	var player := Node.new()
	player.name = "Merlin"
	add_child(player)
	var enemy := Node.new()
	enemy.name = "Enemy_0"
	add_child(enemy)
	var life = ENEMY_LIFE_SCRIPT.new()
	life.name = "LifeComponent"
	life.max_hp = 10
	enemy.add_child(life)

	var context := {
		"player_controller": player,
		"source_node": player,
		"character_stats": stats,
		"targets": [enemy],
	}
	var count: int = await COMPANION_SERVICE.execute_turn_end(stats, context)
	_assert_eq("猎犬执行 1 个效果", str(count), "1")
	_assert_eq("猎犬造成 3 点伤害", str(life.current_hp), "7")

	player.queue_free()


# =========================================================
# 战斗立绘
# =========================================================

func _test_view() -> void:
	var stats := _new_stats()
	COMPANION_SERVICE.grant(stats, "village_guard")

	var root = PLAYER_CHARACTER_SCENE.instantiate()
	add_child(root)
	var view = root.get_node_or_null("CompanionView")
	_assert_true("角色场景含 CompanionView", view != null)
	if view != null:
		view.setup(stats)
		_assert_true("随从立绘显示", view.visible)
		var sprite := view.get_node_or_null("Sprite") as Sprite2D
		_assert_true("随从贴图已加载", sprite != null and sprite.texture != null)
	root.queue_free()


# =========================================================
# 战斗集成
# =========================================================

func _test_battle_integration() -> void:
	var stats := _new_stats()
	COMPANION_SERVICE.grant(stats, "village_guard")

	var scene = load("res://Battle/battle.tscn")
	if scene == null:
		_assert_true("battle.tscn 可加载", false)
		return
	var battle = scene.instantiate()
	battle.character_stats = stats
	add_child(battle)
	await get_tree().create_timer(2.0).timeout

	var view = battle.get_node_or_null("BattlefieldLayer/PlayerCharacter/CompanionView")
	_assert_true("战斗中显示随从立绘", view != null and view.visible)

	var block = battle.player_controller.get_node_or_null("BlockComponent")
	_assert_true("玩家有护甲组件", block != null)
	if block != null:
		var before: int = block.current_block
		var count: int = await battle.companion_controller.trigger_player_turn_end()
		_assert_eq("战斗中随从执行 1 个效果", str(count), "1")
		_assert_eq("战斗中随从加盾", str(block.current_block - before), "4")

	battle.queue_free()
	await get_tree().process_frame


# =========================================================
# 辅助
# =========================================================

func _new_stats() -> CharacterStats:
	var stats := CharacterStats.new()
	stats.init_from_data(MERLIN)
	return stats


func _on_companion_changed(_companion_id: String) -> void:
	_changed_count += 1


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
