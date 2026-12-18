extends Node

# =========================================================
# ChoiceOverlay 回归测试 (Demo 1.8 修复)
# 覆盖：大量卡牌选项可滚动、卡面显示、多选上限、确认回传
# =========================================================

const OVERLAY_SCENE := preload("res://Scenes/UI/choice_overlay.tscn")
const SPADES_A := preload("res://Data/Cards/spades_a.tres")

var _failures := 0
var _last_result: Dictionary = {}


func _ready() -> void:
	Log.d("[test_choice_overlay] ====== START ======")

	var overlay = OVERLAY_SCENE.instantiate()
	add_child(overlay)
	await get_tree().process_frame

	# 构造 30 张卡，模拟弃牌堆过多
	var options: Array = []
	for i in range(30):
		var card = CardInstance.from_template(SPADES_A)
		card.id = "test_card_%d" % i
		options.append({
			"id": str(i),
			"label": "卡 %d" % i,
			"enabled": true,
			"payload": card,
		})

	overlay._mode = "multi"
	overlay._min = 1
	overlay._max = 2
	overlay._options = options
	overlay._rebuild_options()
	await get_tree().process_frame

	_assert_eq("选项节点数量", str(overlay._option_nodes.size()), "30")

	var grid: GridContainer = null
	for child in overlay._option_box.get_children():
		if child is GridContainer:
			grid = child
			break
	_assert_true("卡牌使用网格布局", grid != null)
	if grid != null:
		_assert_eq("卡牌节点数量", str(grid.get_child_count()), "30")
		_assert_true("卡面是 CardUI", grid.get_child(0) is CardUI)
		_assert_true("卡面允许滚轮穿透", grid.get_child(0).mouse_filter == Control.MOUSE_FILTER_PASS)

	var scroll: ScrollContainer = overlay.get_node_or_null("Root/Panel/VBox/OptionScroll")
	_assert_true("存在滚动容器", scroll != null)
	if scroll != null:
		_assert_true("纵向滚动可用", scroll.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED)

	# 多选上限
	overlay._on_option_pressed("0")
	overlay._on_option_pressed("1")
	_assert_eq("选中 2 张", str(overlay._selected_ids.size()), "2")
	overlay._on_option_pressed("2")
	_assert_eq("超过上限不增加", str(overlay._selected_ids.size()), "2")

	# 取消一张
	overlay._on_option_pressed("0")
	_assert_eq("取消后 1 张", str(overlay._selected_ids.size()), "1")

	# 确认回传
	overlay._selection_done.connect(func(result): _last_result = result)
	overlay._on_confirm()
	_assert_true("确认有回传", not _last_result.is_empty())
	_assert_eq("回传 1 张", str(_last_result.get("payloads", []).size()), "1")

	overlay.queue_free()
	await get_tree().process_frame

	Log.d("[test_choice_overlay] ====== END ======")
	if _failures > 0:
		Log.d("[test_choice_overlay] FAIL: %d case(s)" % _failures)
		get_tree().quit(1)
		return
	Log.d("[test_choice_overlay] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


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
