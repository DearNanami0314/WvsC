class_name VictoryScreen
extends CanvasLayer

# =========================================================
# 结算界面 (Demo 0.95 → Demo 1.0 改造)
# 职责：战斗结束时显示胜利/失败 + 统计数据
#   - Demo 1.0: 继续按钮回调 RunManager.on_battle_resolved()
#     而非 reload_current_scene()，实现探索↔战斗场景切换
# =========================================================

@onready var title_label: Label = $Panel/Title
@onready var stats_label: Label = $Panel/Stats
@onready var continue_button: Button = $Panel/ContinueButton

## 战斗结果文本（"Victorious!" / "Game Over" 等）
var _result_text: String = ""


func _ready() -> void:
	visible = false
	continue_button.pressed.connect(_on_continue_pressed)


## 显示结算结果
## is_win: 是否胜利  stats: 统计字典  result_text: 结果文本（传给 RunManager）
func show_result(is_win: bool, stats: Dictionary, result_text: String = "") -> void:
	_result_text = result_text if not result_text.is_empty() else ("Victorious!" if is_win else "Game Over")
	title_label.text = "胜利！" if is_win else "失败..."
	title_label.add_theme_color_override("font_color", Color(1, 0.9, 0.3) if is_win else Color(1, 0.3, 0.3))

	stats_label.text = _format_stats(stats)
	visible = true


func _format_stats(data: Dictionary) -> String:
	return "回合数: %d\n承受伤害: %d\n销毁卡牌: %d\n最终牌库: %d 张" % [
		data.get("turns", 0),
		data.get("total_damage_taken", 0),
		data.get("cards_destroyed", 0),
		data.get("final_deck_size", 0),
	]


func _on_continue_pressed() -> void:
	# Demo 1.0: 探索流程中回调 RunManager
	if RunManager.run_state != null:
		RunManager.on_battle_resolved(_result_text)
	else:
		# 独立测试模式：重新加载战斗场景
		get_tree().reload_current_scene()
