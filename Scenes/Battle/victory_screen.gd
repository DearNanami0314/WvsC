class_name VictoryScreen
extends CanvasLayer

# =========================================================
# 结算界面 (Demo 0.95 → Demo 1.0 改造)
# 职责：战斗结束时显示胜利/失败 + 统计数据
#   - Demo 1.0: 继续按钮回调 RunManager.on_battle_resolved()
#     而非 reload_current_scene()，实现探索↔战斗场景切换
# 交互：点击「继续」/ 按 Enter / Space / ESC → 触发继续
# =========================================================

@onready var title_label: Label = $Panel/Title
@onready var stats_label: Label = $Panel/Stats
@onready var continue_button: Button = $Panel/ContinueButton

## 战斗结果文本（"Victorious!" / "Game Over" 等）
var _result_text: String = ""


func _ready() -> void:
	layer = 50  # 高于 SystemHUD(10) 和 Battle 场景内的 UI
	visible = false
	continue_button.pressed.connect(_on_continue_pressed)


## 显示结算结果
## is_win: 是否胜利  stats: 统计字典  result_text: 结果文本（传给 RunManager）
func show_result(is_win: bool, stats: Dictionary, result_text: String = "") -> void:
	_result_text = result_text if not result_text.is_empty() else ("Victorious!" if is_win else "Game Over")
	Log.d("[VictoryScreen] show_result 调用: is_win=%s, result_text=%s" % [str(is_win), _result_text])
	title_label.text = "胜利！" if is_win else "失败..."
	title_label.add_theme_color_override("font_color", Color(1, 0.9, 0.3) if is_win else Color(1, 0.3, 0.3))

	stats_label.text = _format_stats(stats)
	visible = true
	# grab_focus 让 Enter/Space 能触发按钮（Button 默认支持 ui_accept 信号）
	continue_button.grab_focus()
	Log.d("[VictoryScreen] 面板已显示，ContinueButton 已 grab_focus，等待玩家点击/Enter/Space")


## 拦截 Enter/Space — 即使焦点丢失也能继续
## 注意：ESC 不推进下一步，只关闭面板（防误操作）
func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if not (event is InputEventKey) or not event.pressed:
		return
	match event.keycode:
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			Log.d("[VictoryScreen] 检测到 Enter/Space，触发 _on_continue_pressed")
			_on_continue_pressed()
			get_viewport().set_input_as_handled()


func _format_stats(data: Dictionary) -> String:
	return "回合数: %d\n承受伤害: %d\n销毁卡牌: %d\n最终牌库: %d 张" % [
		data.get("turns", 0),
		data.get("total_damage_taken", 0),
		data.get("cards_destroyed", 0),
		data.get("final_deck_size", 0),
	]


func _on_continue_pressed() -> void:
	Log.d("[VictoryScreen] _on_continue_pressed 入口, run_state=%s, _result_text=%s" % [
		str(RunManager.run_state), _result_text
	])
	# Demo 1.0: 探索流程中回调 RunManager
	if RunManager.run_state != null:
		Log.d("[VictoryScreen] 调用 RunManager.on_battle_resolved(%s)..." % _result_text)
		RunManager.on_battle_resolved(_result_text)
		Log.d("[VictoryScreen] RunManager.on_battle_resolved 已返回")
	else:
		Log.d("[VictoryScreen] run_state 为空 → 独立测试模式，reload_current_scene")
		get_tree().reload_current_scene()
