class_name SettlementPanel
extends CanvasLayer

# =========================================================
# 结算面板 (Demo 1.0 → 1.9-P6)
# 职责：展示统计数据 + 解锁提示，交给 ExplorationManager 决定继续/结束
# =========================================================

signal settlement_continue_requested

@onready var panel: Panel = $Panel
@onready var title_label: Label = $Panel/TitleLabel
@onready var stats_label: Label = $Panel/StatsLabel
@onready var subtitle_label: Label = $Panel/SubtitleLabel
@onready var continue_button: Button = $Panel/ContinueButton


func _ready() -> void:
	visible = false
	continue_button.pressed.connect(_on_continue_pressed)


## 展示结算（由 ExplorationManager 调用）
func show_settlement(node: SettlementNode) -> void:
	title_label.text = node.settlement_title
	subtitle_label.text = node.settlement_subtitle
	if not str(node.unlock_hint).strip_edges().is_empty():
		subtitle_label.text += "\n" + str(node.unlock_hint)

	# 格式化统计数据
	var stats := RunManager.character_stats
	var text := ""
	if stats:
		for key in node.stats_to_show:
			var value := stats.get_stat(key)
			text += "%s: %d\n" % [_stat_display_name(key), value]
		text += "\n最终牌库: %d 张" % stats.get_total_cards()
		text += "\n金币余额: %d" % stats.gold
	stats_label.text = text

	visible = true


func _on_continue_pressed() -> void:
	visible = false
	settlement_continue_requested.emit()


func _stat_display_name(key: String) -> String:
	match key:
		"battles_won":
			return "战斗胜利"
		"battles_fought":
			return "战斗场次"
		"total_damage_dealt":
			return "总输出伤害"
		"total_damage_taken":
			return "总承受伤害"
		"cards_destroyed":
			return "销毁卡牌"
		_:
			return key
