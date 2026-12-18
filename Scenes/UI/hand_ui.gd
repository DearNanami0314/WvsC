class_name HandUI
extends HBoxContainer

const CARD_UI_SCENE := preload("res://Scenes/CardUI/card_ui.tscn")
const PATTERN_ENGINE_SCRIPT := preload("res://Core/Pattern/pattern_engine.gd")
const SKILL_RESOLVER_SCRIPT := preload("res://Core/Resolver/skill_resolver.gd")

# =========================================================
# 手牌可视化容器
# 职责：监听 Events.hand_changed 并刷新手牌 UI
# =========================================================

var pattern_engine = PATTERN_ENGINE_SCRIPT.new()
var skill_resolver = SKILL_RESOLVER_SCRIPT.new()
var selected_ids: Dictionary = {}
var selected_cards: Array = []

# 交互式选择模式（受伤弃手牌等）
var _selection_mode := false
var _select_min := 0
var _select_max := 0
signal _selection_done(cards: Array)

## 主动型牌（K）预览是否显示特殊技能（默认是）
var _preview_is_special: bool = true

## 当前选牌满足的牌型候选（按优先级降序）与当前选中的候选索引
## 例：同花顺 → [同花, 顺子]，右键 token 循环切换
var _pattern_candidates: Array = []
var _candidate_index: int = 0

## 弃牌阶段选牌上限（0=不限制）
var _discard_limit: int = 0
var _last_cards: Array = []
var _last_hand_separation: float = 0.0


func _ready() -> void:
	Events.hand_changed.connect(_on_hand_changed)
	Events.card_status_changed.connect(_on_card_status_changed)
	Events.hand_selection_confirm_pressed.connect(_on_selection_confirm)
	Events.skill_toggle_requested.connect(_on_skill_toggle_requested)
	Events.pattern_toggle_requested.connect(_on_skill_toggle_requested)
	Events.discard_limit_set.connect(_on_discard_limit_set)
	Events.phase_changed.connect(_on_phase_changed)
	get_viewport().size_changed.connect(_on_viewport_size_changed)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed:
		return
	# S键：一键理牌
	if event.keycode == KEY_S:
		Events.sort_hand_requested.emit()
		get_viewport().set_input_as_handled()


## 阶段变化时重置弃牌选牌限制
## 进入弃牌阶段：清空 selected_ids（避免上一阶段残留选中计入限制）
## 离开弃牌阶段：清零 _discard_limit
func _on_phase_changed(phase: int) -> void:
	if phase == Phase.PlayerPhase.DISCARD:
		# 进入弃牌阶段：清空选中（之前在出牌阶段选的牌不应计入弃牌数量限制）
		# _discard_limit 由后续的 discard_limit_set 信号设置
		if not selected_ids.is_empty():
			Log.d("[DBG-HandUI] 进入弃牌阶段，清空 selected_ids (原 %d 张)" % selected_ids.size())
			selected_ids.clear()
			_refresh_selection_highlight()
	else:
		_discard_limit = 0


# =========================================================
# 交互式选牌（可 await）— 受伤弃手牌复用此机制
# 进入选择模式：玩家在手牌区点选高亮，确认后返回选中的牌
# =========================================================
func select_cards_async(min_count: int, max_count: int, prompt: String) -> Array:
	_selection_mode = true
	_select_min = min_count
	_select_max = max_count
	selected_ids.clear()
	_refresh_selection_highlight()
	Events.hand_selection_started.emit(prompt, min_count, max_count)
	Events.hand_selection_count_changed.emit(0, min_count, max_count)

	var cards: Array = await _selection_done

	_selection_mode = false
	selected_ids.clear()
	_refresh_selection_highlight()
	Events.hand_selection_ended.emit()
	return cards


func _on_selection_confirm() -> void:
	if not _selection_mode:
		return
	var count := selected_ids.size()
	if count < _select_min or count > _select_max:
		return
	var result: Array = []
	var seen := {}
	for child in get_children():
		var card_ui := child as CardUI
		if card_ui == null or card_ui.card_data == null:
			continue
		var key := _get_card_key(card_ui.card_data)
		if selected_ids.has(key) and not seen.has(key):
			seen[key] = true
			result.append(card_ui.card_data)
	_selection_done.emit(result)


func _refresh_selection_highlight() -> void:
	for child in get_children():
		var card_ui := child as CardUI
		if card_ui and card_ui.card_data:
			card_ui.selected = selected_ids.has(_get_card_key(card_ui.card_data))


func _on_hand_changed(cards: Array) -> void:
	_render_cards(cards)


func _on_card_status_changed(_card, _status) -> void:
	# 卡牌状态不影响手牌数组，但需要刷新卡面徽标
	_render_cards(_last_cards)


func _render_cards(cards: Array) -> void:
	_last_cards = cards.duplicate()
	Log.d("[DBG-HandUI] _render_cards: 手牌数=%d, 选中数=%d" % [cards.size(), selected_ids.size()])
	_prune_selection(cards)

	# 立即从树中移除旧卡，避免同一帧内旧 CardUI + 新 CardUI 被重复统计
	for child in get_children():
		remove_child(child)
		child.queue_free()

	_apply_hand_spacing(cards.size())

	for card_data: CardData in cards:
		var card_ui := CARD_UI_SCENE.instantiate() as CardUI
		add_child(card_ui)
		card_ui.card_data = card_data
		card_ui.clicked.connect(_on_card_ui_clicked)
		card_ui.selected = selected_ids.has(_get_card_key(card_data))
		# 腐蚀视觉效果 + 卡牌状态徽标
		if card_data is CardInstance:
			card_ui.set_card_statuses(
				card_data.get_status_labels(),
				card_data.is_play_blocked(),
				card_data.get_status_tooltip()
			)
			if card_data.corrupted:
				card_ui.corrupted = true

	_update_pattern_hint()


func _on_viewport_size_changed() -> void:
	_apply_hand_spacing(_last_cards.size())


## 根据手牌数量调整重叠间距，避免 14 张牌被挤出屏幕
func _apply_hand_spacing(count: int) -> void:
	const CARD_WIDTH := 115.0
	const SCREEN_MARGIN := 120.0
	var viewport_width := get_viewport_rect().size.x
	if viewport_width <= 0.0:
		viewport_width = 1280.0
	var max_width := maxf(viewport_width - SCREEN_MARGIN, CARD_WIDTH)
	var separation := 0.0
	if count > 1:
		var total := float(count) * CARD_WIDTH
		if total > max_width:
			separation = (max_width - total) / float(count - 1)
	_last_hand_separation = separation
	add_theme_constant_override("separation", int(round(separation)))


func _on_card_ui_clicked(card_data: CardData) -> void:
	if not card_data:
		Log.d("[DBG-HandUI] 点击收到 null card_data, 丢弃")
		return

	var card_key := _get_card_key(card_data)
	Log.d("[DBG-HandUI] 点击 id=%s key=%s" % [card_data.id, card_key])

	# 选择模式：受伤弃手牌等，限制 max，不做牌型预览
	if _selection_mode:
		if selected_ids.has(card_key):
			selected_ids.erase(card_key)
		else:
			if selected_ids.size() >= _select_max:
				Log.d("[DBG-HandUI] 选择模式已达上限 %d, 忽略" % _select_max)
				return
			selected_ids[card_key] = true
		_refresh_selection_highlight()
		Events.hand_selection_count_changed.emit(selected_ids.size(), _select_min, _select_max)
		return

	# 正常选牌模式
	var was_selected := selected_ids.has(card_key)
	if was_selected:
		selected_ids.erase(card_key)
		Events.card_unselected.emit(card_data)
		Log.d("[DBG-HandUI] → 取消选中, 当前选中数=%d" % selected_ids.size())
	else:
		# 弃牌阶段：限制选牌数量
		if _discard_limit > 0 and selected_ids.size() >= _discard_limit:
			Log.d("[DBG-HandUI] 弃牌上限已满: selected=%d >= limit=%d, 不可继续选中" % [selected_ids.size(), _discard_limit])
			return
		selected_ids[card_key] = true
		Events.card_selected.emit(card_data)
		Log.d("[DBG-HandUI] → 设为选中, 当前选中数=%d (limit=%d)" % [selected_ids.size(), _discard_limit])

	# 选中变化时重置为特殊技能优先
	_preview_is_special = true

	# 刷新当前 UI 的高亮状态
	for child in get_children():
		var card_ui := child as CardUI
		if card_ui:
			card_ui.selected = selected_ids.has(_get_card_key(card_ui.card_data))

	_update_pattern_hint()


func request_play_selected() -> void:
	if selected_cards.is_empty():
		Log.d("[HandUI] 当前未选牌，无法打出")
		return

	Events.play_cards_requested.emit(selected_cards.duplicate())


func request_discard_selected() -> void:
	if selected_cards.is_empty():
		Log.d("[HandUI] 当前未选牌，无法弃置")
		return

	Events.discard_cards_requested.emit(selected_cards.duplicate())


func _prune_selection(current_cards: Array) -> void:
	var alive_keys := {}
	for c: CardData in current_cards:
		alive_keys[_get_card_key(c)] = true

	var to_remove: Array = []
	for key in selected_ids.keys():
		if not alive_keys.has(key):
			to_remove.append(key)

	for key in to_remove:
		selected_ids.erase(key)


func _update_pattern_hint() -> void:
	selected_cards.clear()
	var seen := {}
	for child in get_children():
		var card_ui := child as CardUI
		if card_ui == null or card_ui.card_data == null:
			continue
		var key := _get_card_key(card_ui.card_data)
		if not selected_ids.has(key):
			continue
		# 同一实例只统计一次，避免重绘/重复子节点导致牌型虚增
		if seen.has(key):
			continue
		seen[key] = true
		selected_cards.append(card_ui.card_data)

	# 重新计算牌型候选；候选集合变化（换牌）时重置索引，否则保留（右键切换时）
	var new_candidates: Array = pattern_engine.detect_all(selected_cards)
	if str(new_candidates) != str(_pattern_candidates):
		_pattern_candidates = new_candidates
		_candidate_index = 0

	var pattern_type: int = _current_pattern()
	var pattern_text := PatternTypes.to_text(pattern_type)
	Events.pattern_updated.emit(pattern_type, pattern_text)
	Events.pattern_candidates_updated.emit(_pattern_candidates)
	_emit_skill_preview(pattern_type)


## 当前选中的牌型（候选中的第 _candidate_index 个；无候选返回 INVALID）
func _current_pattern() -> int:
	if _pattern_candidates.is_empty():
		return PatternTypes.Type.INVALID
	_candidate_index = clampi(_candidate_index, 0, _pattern_candidates.size() - 1)
	return int(_pattern_candidates[_candidate_index])


## 技能表来自当前角色（RunManager.character_stats），每次预览前同步一次
func _ensure_skill_resolver() -> void:
	var stats = RunManager.character_stats
	if stats != null:
		skill_resolver.configure(stats.skill_slots)


func _emit_skill_preview(pattern_type: int) -> void:
	if selected_cards.is_empty() or pattern_type == PatternTypes.Type.INVALID:
		Events.skill_preview_updated.emit(pattern_type, "", "none", [])
		return

	_ensure_skill_resolver()
	var skill: Skill = skill_resolver.get_skill_for_pattern(pattern_type, selected_cards)
	var skill_name := skill.skill_name if skill else "null"
	var target_type := skill.get_target_type_key() if skill and skill.has_method("get_target_type_key") else "none"

	# 单张主动型牌：优先展示特殊技能（蛇毒/猎刃印记等）
	if pattern_type == PatternTypes.Type.SINGLE and selected_cards.size() == 1:
		var card := selected_cards[0] as CardData
		if card and card.special and card.special.has_active():
			if _preview_is_special:
				skill_name = card.special.active_label
				# 按花色判断目标类型：♠♣→单体敌人(拖拽)，♥♦→自身(点击)
				target_type = _get_active_target_type(card)
			# else: 保持默认的单张花色技能（暗影刺击等）

	Log.d("[DBG-HandUI] 技能预览: pattern=%d cards=%d skill=%s target=%s" % [
		pattern_type, selected_cards.size(), skill_name, target_type,
	])
	Events.skill_preview_updated.emit(
		pattern_type,
		skill_name,
		target_type,
		selected_cards.duplicate(),
	)


## 切换预览：优先处理"多牌型候选"（循环），其次"主动型单张"的特殊/通用
func _on_skill_toggle_requested() -> void:
	# 多牌型候选（如 同花顺）→ 循环切换
	if _pattern_candidates.size() >= 2:
		_candidate_index = (_candidate_index + 1) % _pattern_candidates.size()
		Log.d("[HandUI] 切换牌型候选: index=%d -> %s" % [_candidate_index, PatternTypes.to_text(_current_pattern())])
		_update_pattern_hint()
		return

	# 主动型单张 → 特殊/通用技能切换
	if selected_cards.size() != 1:
		return
	var card := selected_cards[0] as CardData
	if card == null or card.special == null or not card.special.has_active():
		return
	_preview_is_special = not _preview_is_special
	Log.d("[HandUI] 切换技能预览: is_special=%s" % str(_preview_is_special))
	_update_pattern_hint()


## 根据花色判断主动型K牌的目标类型
## ♠♣ → single_enemy（拖拽选敌）；♥♦ → self（点击直接释放）
func _get_active_target_type(card: CardData) -> String:
	match card.suit:
		CardData.Suit.SPADE, CardData.Suit.CLUB:
			return "single_enemy"
		CardData.Suit.HEART, CardData.Suit.DIAMOND:
			return "self"
		_:
			return "single_enemy"


## 获取卡牌的唯一标识（CardInstance 用 instance_id，普通 CardData 用 id）
func _get_card_key(card: CardData) -> String:
	if card is CardInstance and card.instance_id != "":
		return card.instance_id
	return card.id


## 弃牌阶段设置选牌上限
func _on_discard_limit_set(count: int) -> void:
	_discard_limit = count
	Log.d("[HandUI] 弃牌选牌上限设为: %d (current selected_ids.size=%d)" % [count, selected_ids.size()])
	if count > 0:
		Events.append_battle_log("弃置 %d 张牌（选中后点'弃置'）" % count, "HAND")
