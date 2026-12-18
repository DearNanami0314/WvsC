extends Node

# =========================================================
# 手牌布局稳定性回归测试
# 覆盖：反复刷新手牌（理牌/弃牌）后容器位置与宽度不漂移
# =========================================================

const HAND_SCENE := preload("res://Scenes/UI/hand_ui.tscn")
const CARD := preload("res://Data/Cards/spades_a.tres")

var _failures := 0


func _ready() -> void:
	Log.d("[test_hand_layout] ====== START ======")
	await _test_repeated_render_keeps_position()
	await _test_pattern_error_hint()

	Log.d("[test_hand_layout] ====== END ======")
	if _failures > 0:
		Log.d("[test_hand_layout] FAIL: %d case(s)" % _failures)
		get_tree().quit(1)
		return
	Log.d("[test_hand_layout] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _test_repeated_render_keeps_position() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(root)
	var hand = HAND_SCENE.instantiate()
	root.add_child(hand)
	await _wait_frames(2)

	var layout_wide: bool = hand.size.x > 1000.0
	_assert_true("手牌容器宽度铺满可用区域", layout_wide)
	var cards: Array = []
	for _i in range(7):
		cards.append(CARD)

	Events.hand_changed.emit(cards)
	await _wait_frames(2)
	var base_pos: Vector2 = hand.position
	var base_size: Vector2 = hand.size
	_assert_true("首次渲染后宽度正常", base_size.x > 1000.0)

	for i in range(3):
		if i == 1:
			cards.reverse()
		Events.hand_changed.emit(cards)
		await _wait_frames(2)
		_assert_true("第 %d 次渲染后位置不漂移" % (i + 1), hand.position == base_pos)
		_assert_true("第 %d 次渲染后宽度不收缩" % (i + 1), hand.size == base_size)

	layer.queue_free()
	await _wait_frames(1)


func _test_pattern_error_hint() -> void:
	var hint = load("res://Scenes/UI/pattern_hint_ui.tscn").instantiate()
	add_child(hint)
	await _wait_frames(1)
	Events.pattern_updated.emit(PatternTypes.Type.PAIR, "对子")
	_assert_eq("牌型提示正常文本", str(hint.text), "当前牌型：对子")
	Events.pattern_error_requested.emit("本回合只能使用一次非单张牌型技能")
	_assert_eq("错误提示替换牌型文本", str(hint.text), "本回合只能使用一次非单张牌型技能")
	_assert_true("错误提示变色", hint.modulate.g < 0.9)
	hint._restore_text()
	_assert_eq("错误提示后恢复牌型文本", str(hint.text), "当前牌型：对子")
	hint.queue_free()
	await _wait_frames(1)


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _assert_true(label: String, cond: bool) -> void:
	if cond:
		Log.d("  PASS %s" % label)
	else:
		_failures += 1
		Log.d("  FAIL %s" % label)


func _assert_eq(label: String, actual: String, expected: String) -> void:
	if actual == expected:
		Log.d("  PASS %s" % label)
	else:
		_failures += 1
		Log.d("  FAIL %s: actual=%s expected=%s" % [label, actual, expected])
