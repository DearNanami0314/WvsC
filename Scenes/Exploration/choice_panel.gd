class_name ChoicePanel
extends CanvasLayer

# =========================================================
# 选择面板 (Demo 1.0)
# 职责：展示事件描述 + 选项按钮列表，玩家选择一个
#   - 由 ExplorationManager._enter_choice() 调用 show_choices()
#   - 玩家点击选项按钮 → 发射 Events.event_choice_selected(index)
#   - 纯表现层，不含游戏逻辑（条件检查在 ExplorationManager 中做）
# =========================================================

@onready var panel: Panel = $Panel
@onready var title_label: Label = $Panel/TitleLabel
@onready var text_label: Label = $Panel/TextLabel
@onready var options_vbox: VBoxContainer = $Panel/OptionsScroll/OptionsVBox


func _ready() -> void:
	visible = false
	Events.event_choice_selected.connect(_on_choice_selected)


## 展示选项（由 ExplorationManager 调用）
func show_choices(node: ChoiceNode) -> void:
	title_label.text = node.display_name
	text_label.text = node.event_text

	# 清除旧按钮
	for child in options_vbox.get_children():
		child.queue_free()

	# 创建选项按钮
	var stats := RunManager.character_stats
	for i in range(node.options.size()):
		var option := node.options[i]
		if option == null:
			continue

		# 检查条件（隐藏不可选项）
		if option.condition and not option.condition.is_met(stats):
			if option.hides_if_unmet:
				continue  # 隐藏
			# else: 显示但禁用

		var btn := Button.new()
		btn.text = option.label
		btn.custom_minimum_size = Vector2(0, 50)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 20)

		# 禁用不可选项
		if option.condition and not option.condition.is_met(stats):
			btn.disabled = true

		# 连接点击信号（闭包捕获 index）
		var index := i
		btn.pressed.connect(func(): _on_option_pressed(index))

		options_vbox.add_child(btn)

	visible = true


func _on_option_pressed(index: int) -> void:
	visible = false
	Events.event_choice_selected.emit(index)


func _on_choice_selected(_index: int) -> void:
	# 由 ExplorationManager 处理，这里无需做事
	pass
