class_name RewardScreen
extends CanvasLayer

# =========================================================
# 奖励界面 (Demo 1.8-P4)
# 职责：
#   - 显示金币 / 固定奖励 / 三选一候选
#   - 确认或跳过；发放后返回探索
# =========================================================

const REWARD_SERVICE := preload("res://Core/Rewards/reward_service.gd")
const DETAIL_HOVER := preload("res://Core/Details/detail_hover.gd")
const CARD_DETAIL := preload("res://Core/Details/builders/card_detail_builder.gd")
const SKILL_DETAIL := preload("res://Core/Details/builders/skill_detail_builder.gd")
const BUFF_DETAIL := preload("res://Core/Details/builders/buff_detail_builder.gd")
const REWARD_DETAIL := preload("res://Core/Details/builders/reward_detail_builder.gd")

@onready var title_label: Label = $Panel/VBox/Title
@onready var gold_label: Label = $Panel/VBox/Gold
@onready var fixed_label: Label = $Panel/VBox/Fixed
@onready var groups_box: VBoxContainer = $Panel/VBox/Groups
@onready var confirm_button: Button = $Panel/VBox/Buttons/Confirm
@onready var skip_button: Button = $Panel/VBox/Buttons/Skip

var _bundle: Dictionary = {}
var _result_text: String = "Victorious!"
## group index → Array[item]
var _selections: Dictionary = {}
## 防止确认/跳过被连点导致重复发奖
var _finished: bool = false


func _ready() -> void:
	layer = 50
	confirm_button.pressed.connect(_on_confirm)
	skip_button.pressed.connect(_on_skip)
	visible = false


func show_bundle(bundle: Dictionary, _battle_stats: Dictionary, result_text: String = "") -> void:
	_bundle = bundle
	_result_text = result_text if not result_text.is_empty() else "Victorious!"
	_selections.clear()
	_finished = false
	confirm_button.disabled = false
	skip_button.disabled = false

	title_label.text = "胜利"
	gold_label.text = "获得金币：%d" % int(bundle.get("gold", 0))

	var fixed_parts: Array = []
	for c in bundle.get("cards", []):
		if c is CardData:
			fixed_parts.append("卡牌：%s %s" % [c.get_short_text(), c.display_name])
	for s in bundle.get("skills", []):
		if s is Skill:
			fixed_parts.append("技能：%s" % s.skill_name)
	for b in bundle.get("buffs", []):
		if b is BattleBuffData:
			fixed_parts.append("BUFF：%s（%d 场）" % [b.buff_name, b.duration_battles])
	fixed_label.text = "\n".join(fixed_parts)
	fixed_label.visible = not fixed_parts.is_empty()
	DETAIL_HOVER.attach(fixed_label, func(): return REWARD_DETAIL.build_fixed(_bundle))

	_build_groups()
	visible = true
	Log.d("[RewardScreen] 显示奖励: gold=%d, groups=%d" % [int(bundle.get("gold", 0)), bundle.get("groups", []).size()])


# =========================================================
# 构建
# =========================================================

func _build_groups() -> void:
	for child in groups_box.get_children():
		child.queue_free()

	var groups: Array = _bundle.get("groups", [])
	for gi in range(groups.size()):
		var group: Dictionary = groups[gi]
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 4)
		groups_box.add_child(box)

		var head := Label.new()
		head.text = str(group.get("label", "选择"))
		if bool(group.get("skippable", true)):
			head.text += "（可跳过）"
		box.add_child(head)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		box.add_child(row)

		for item in group.get("candidates", []):
			var btn := Button.new()
			btn.toggle_mode = true
			btn.custom_minimum_size = Vector2(220, 64)
			btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			btn.text = _candidate_text(str(group.get("kind", "")), item)
			btn.pressed.connect(_on_candidate_pressed.bind(gi, item, btn))
			row.add_child(btn)
			var kind := str(group.get("kind", ""))
			DETAIL_HOVER.attach(btn, func(): return _candidate_payload(kind, item))


func _candidate_text(kind: String, item) -> String:
	match kind:
		"skill":
			if item is Skill:
				var slot_text := REWARD_SERVICE.get_skill_slot_text(item, RunManager.character_stats)
				return "%s\n%s" % [item.skill_name, slot_text]
		"buff":
			if item is BattleBuffData:
				return "%s（%d 场）\n%s" % [item.buff_name, item.duration_battles, item.description]
		_:
			if item is CardData:
				return "%s %s" % [item.get_short_text(), item.display_name]
	return "?"


func _candidate_payload(kind: String, item):
	match kind:
		"skill":
			return SKILL_DETAIL.build(item, RunManager.character_stats)
		"buff":
			return BUFF_DETAIL.build(item)
		_:
			return CARD_DETAIL.build(item)


func _on_candidate_pressed(group_index: int, item, button: Button) -> void:
	var groups: Array = _bundle.get("groups", [])
	if group_index < 0 or group_index >= groups.size():
		return
	var group: Dictionary = groups[group_index]
	var pick_count := maxi(int(group.get("pick_count", 1)), 1)

	if not button.button_pressed:
		var current: Array = _selections.get(group_index, [])
		current.erase(item)
		_selections[group_index] = current
		return

	if pick_count <= 1:
		for sibling in button.get_parent().get_children():
			if sibling is Button and sibling != button:
				sibling.button_pressed = false
		_selections[group_index] = [item]
	else:
		var current: Array = _selections.get(group_index, [])
		current.erase(item)
		current.append(item)
		while current.size() > pick_count:
			current.pop_front()
		_selections[group_index] = current


# =========================================================
# 确认 / 跳过
# =========================================================

func _on_confirm() -> void:
	_finish(false)


func _on_skip() -> void:
	_finish(true)


func _finish(skip_all: bool) -> void:
	if _finished:
		return
	_finished = true
	confirm_button.disabled = true
	skip_button.disabled = true
	var detail := get_node_or_null("/root/DetailService")
	if detail != null and detail.has_method("close"):
		detail.close()
	var stats = RunManager.character_stats
	if stats == null:
		Log.d("[RewardScreen] 没有 character_stats，直接返回")
		RunManager.on_battle_resolved(_result_text, true)
		return

	var selections := {} if skip_all else _selections
	var summary: Dictionary = REWARD_SERVICE.grant(_bundle, selections, stats)
	Events.gold_changed.emit(int(stats.gold))
	Log.s("奖励已领取: 金币+%d 卡+%d 技能+%d BUFF+%d" % [
		int(summary.get("gold", 0)), int(summary.get("cards", 0)),
		int(summary.get("skills", 0)), int(summary.get("buffs", 0))
	], "REWARD")
	# 奖励已在这里发放，RunManager 不再重复发
	RunManager.on_battle_resolved(_result_text, true)
	visible = false
