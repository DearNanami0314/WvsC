class_name NarrativePanel
extends CanvasLayer

# =========================================================
# 叙事面板 (Demo 1.0)
# 职责：显示叙事节点的文本内容 + 继续按钮
#   - 监听 Events.narrative_displayed 信号 → 显示文本
#   - 玩家点击"继续" → 发射 Events.narrative_continue_requested
#   - 纯表现层，不含游戏逻辑
# =========================================================

@onready var panel: Panel = $Panel
@onready var title_label: Label = $Panel/TitleLabel
@onready var speaker_label: Label = $Panel/SpeakerLabel
@onready var text_label: Label = $Panel/TextLabel
@onready var continue_button: Button = $Panel/ContinueButton


func _ready() -> void:
	visible = false
	continue_button.pressed.connect(_on_continue_pressed)
	Events.narrative_displayed.connect(_on_narrative_displayed)


## 显示叙事内容
func show_narrative(text: String, title: String, speaker: String) -> void:
	title_label.text = title if not title.is_empty() else "探索"
	title_label.visible = not title.is_empty()

	speaker_label.text = speaker
	speaker_label.visible = not speaker.is_empty()

	text_label.text = text
	visible = true


func _on_narrative_displayed(text: String, title: String, speaker: String) -> void:
	show_narrative(text, title, speaker)


func _on_continue_pressed() -> void:
	visible = false
	Events.narrative_continue_requested.emit()
