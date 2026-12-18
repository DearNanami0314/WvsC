class_name TarotDrawController
extends CanvasLayer

# =========================================================
# 塔罗抽牌视图控制器 (Demo 1.4 / 表现层修订)
# 职责：
#   - 以代码构建抽牌视图 UI（路径主区域 / 右侧候选 / 抽牌堆 / VFX 层）
#   - 持有 TarotDrawStateMachine，驱动"自动抽牌→选择→落定/结算"流程
#   - 只通过 Events 与外界通信；节点牌通过 tarot_node_selected 交 ExplorationManager 接管
#
# 表现约定：
#   - 路径为主区域（左侧放大、横向滚动）
#   - 候选牌较小、靠右
#   - 右下角为抽牌堆（back.png + 剩余数），抽牌时卡片从牌堆飞入候选槽
# 设计：开发文档/塔罗抽牌视图-设计方案.md
# =========================================================

# -------------------------
# 常量
# -------------------------
const STATE_MACHINE_SCRIPT := preload("res://Scenes/Exploration/TarotDraw/tarot_draw_state_machine.gd")
const STATE_SCRIPTS := [
	preload("res://Scenes/Exploration/TarotDraw/tarot_idle_state.gd"),
	preload("res://Scenes/Exploration/TarotDraw/tarot_drawing_state.gd"),
	preload("res://Scenes/Exploration/TarotDraw/tarot_selecting_state.gd"),
	preload("res://Scenes/Exploration/TarotDraw/tarot_effect_selecting_state.gd"),
	preload("res://Scenes/Exploration/TarotDraw/tarot_resolving_state.gd"),
]
const PATH_VIEW_SCRIPT := preload("res://Scenes/Exploration/TarotDraw/tarot_path_view.gd")
const CANDIDATE_VIEW_SCRIPT := preload("res://Scenes/Exploration/TarotDraw/tarot_candidate_view.gd")
const BACK_TEXTURE := preload("res://Art/Tarot/back.png")

# -------------------------
# 运行时
# -------------------------
var _sm: TarotDrawStateMachine = null
var _path_view: TarotPathView = null
var _candidate_view: TarotCandidateView = null
var _pile: TextureRect = null
var _pile_count: Label = null
var _hint_label: Label = null
var _title_label: Label = null
var _root: Control = null
var _vfx_root: Control = null

var _executor := TarotEffectExecutor.new()
var _pending_wheel_candidates: Array = []

## 测试可在实例化后置 false，关闭自动抽牌
var autostart_draw := true


# =========================================================
# 生命周期
# =========================================================

func _ready() -> void:
	layer = 8
	_build_ui()
	_build_state_machine()
	visible = false


func _build_state_machine() -> void:
	_sm = STATE_MACHINE_SCRIPT.new()
	_sm.name = "TarotDrawStateMachine"
	add_child(_sm)
	_sm.setup(self)
	_sm.register_state(TarotDrawStateMachine.STATE_IDLE, STATE_SCRIPTS[0].new())
	_sm.register_state(TarotDrawStateMachine.STATE_DRAWING, STATE_SCRIPTS[1].new())
	_sm.register_state(TarotDrawStateMachine.STATE_SELECTING, STATE_SCRIPTS[2].new())
	_sm.register_state(TarotDrawStateMachine.STATE_EFFECT_SELECTING, STATE_SCRIPTS[3].new())
	_sm.register_state(TarotDrawStateMachine.STATE_RESOLVING, STATE_SCRIPTS[4].new())
	_sm.start(TarotDrawStateMachine.STATE_IDLE)


# =========================================================
# UI 构建
# =========================================================

func _build_ui() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_root)

	# 背景遮罩
	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.03, 0.07, 0.96)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(bg)

	# VFX 层（特效预留）
	_vfx_root = Control.new()
	_vfx_root.name = "VfxLayer"
	_vfx_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vfx_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_vfx_root)

	# 标题
	_title_label = Label.new()
	_title_label.text = "命运之路"
	_title_label.position = Vector2(60, 22)
	_title_label.size = Vector2(900, 56)
	_title_label.add_theme_font_size_override("font_size", 40)
	_root.add_child(_title_label)

	# 路径主区域（左中，放大）
	var path_caption := Label.new()
	path_caption.text = "已走过的路"
	path_caption.position = Vector2(60, 258)
	path_caption.size = Vector2(600, 34)
	path_caption.add_theme_font_size_override("font_size", 22)
	_root.add_child(path_caption)

	_path_view = PATH_VIEW_SCRIPT.new()
	_path_view.name = "PathView"
	_path_view.position = Vector2(60, 300)
	_path_view.size = Vector2(1240, 480)
	_root.add_child(_path_view)

	# 右侧候选区（较小）
	var cand_caption := Label.new()
	cand_caption.text = "命运抉择"
	cand_caption.position = Vector2(1360, 288)
	cand_caption.size = Vector2(460, 34)
	cand_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cand_caption.add_theme_font_size_override("font_size", 24)
	_root.add_child(cand_caption)

	_candidate_view = CANDIDATE_VIEW_SCRIPT.new()
	_candidate_view.name = "CandidateView"
	_candidate_view.position = Vector2(1360, 336)
	_candidate_view.size = Vector2(460, 280)
	_candidate_view.candidate_clicked.connect(_on_candidate_clicked)
	_root.add_child(_candidate_view)

	# 提示
	_hint_label = Label.new()
	_hint_label.position = Vector2(1360, 636)
	_hint_label.size = Vector2(460, 80)
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.text = ""
	_root.add_child(_hint_label)

	# 抽牌堆（右下）
	var pile_caption := Label.new()
	pile_caption.text = "抽牌堆"
	pile_caption.position = Vector2(1750, 660)
	pile_caption.size = Vector2(130, 30)
	pile_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pile_caption.add_theme_font_size_override("font_size", 20)
	_root.add_child(pile_caption)

	_pile = TextureRect.new()
	_pile.name = "DrawPile"
	_pile.texture = BACK_TEXTURE
	_pile.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pile.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_pile.position = Vector2(1760, 700)
	_pile.size = Vector2(110, 220)
	_pile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_pile)

	_pile_count = Label.new()
	_pile_count.name = "Count"
	_pile_count.position = Vector2(1760, 924)
	_pile_count.size = Vector2(110, 40)
	_pile_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pile_count.add_theme_font_size_override("font_size", 26)
	_root.add_child(_pile_count)


# =========================================================
# 公开 API（状态机调用）
# =========================================================

## 显示视图并刷新
func show_view() -> void:
	visible = true
	_refresh_path()
	_update_pile()
	Events.tarot_view_shown.emit()


## 重置到待机状态（ExplorationManager 在回到 AWAITING 时调用）
func enter_idle() -> void:
	if _sm != null:
		_sm.transition_to(TarotDrawStateMachine.STATE_IDLE, {})
	else:
		show_view()


## 隐藏视图
func hide_view() -> void:
	visible = false


## 兼容旧接口（自动抽牌后无按钮）
func set_confirm_mode(_mode: String) -> void:
	pass


## 开始一次抽牌（异步：含从牌堆飞入的动画）
## 首抽：3 张全部从牌堆飞入
## 后续：保留候选区已有牌不动，只把新补的 1 张从牌堆飞入空槽
func begin_draw() -> void:
	var ts := get_tarot_state()
	if ts == null:
		return
	var is_first: bool = ts.is_first_draw()
	var existing_ids: Array[String] = []
	for id in ts.get_candidate_pool():
		existing_ids.append(id)

	if is_first:
		var choices: Array[String] = ts.draw_choices(true)
		_candidate_view.clear_cards()
		_update_pile()
		_set_hint("")
		await _animate_cards_to_slots(choices, 0)
	else:
		# 先确保候选区显示旧的保留牌（去掉上一轮已选中的那张）
		_show_cards_by_ids(existing_ids, "")
		var choices2: Array[String] = ts.draw_choices(false)
		_update_pile()
		_set_hint("")
		# 新补的牌 = 当前选项中不在旧候选里的
		var new_ids: Array[String] = []
		for id in choices2:
			if not existing_ids.has(id):
				new_ids.append(id)
		await _animate_cards_to_slots(new_ids, existing_ids.size())
	Events.tarot_draw_started.emit(is_first)


## 刷新候选区（进入 SelectingState 时调用）
func refresh_candidate_view() -> void:
	var ts := get_tarot_state()
	var stage := get_current_stage()
	if ts == null or stage == null:
		return
	var handles: Array = ts.get_choices()
	var cards: Array = []
	for h in handles:
		cards.append(_find_card(str(h)))
	var priority_handle: String = ts.get_priority_choice(stage)
	_candidate_view.set_cards(cards, handles, priority_handle)
	if not priority_handle.is_empty():
		_set_hint("命运指引：必须优先选择高亮的剧情牌")
	else:
		_set_hint("请选择一张塔罗牌")
	Events.tarot_choices_ready.emit(handles)


## 当前强制优先选择的 card_id（无则空）
func get_priority_choice_id() -> String:
	var ts := get_tarot_state()
	var stage := get_current_stage()
	if ts == null or stage == null:
		return ""
	return ts.get_priority_choice(stage)


## 提示玩家必须先选剧情牌
func flash_locked_hint() -> void:
	_set_hint("必须优先选择高亮的剧情牌！")


## 把选中牌(句柄)加入路径并刷新
func apply_selection_to_path(handle: String) -> void:
	var ts := get_tarot_state()
	if ts == null:
		return
	ts.select_card(handle, true)
	ts.begin_resolve(handle)
	Events.tarot_choice_selected.emit(TarotState.card_id_of(handle))
	_refresh_path()


## 执行效果牌（异步）；wheel 需要 UI 时会设置 pending
func resolve_effect(card: TarotCard, handle: String) -> void:
	var ts := get_tarot_state()
	if ts == null or card == null or card.tarot_effect == null:
		return
	var add_to_path: bool = card.tarot_effect.adds_to_path
	ts.select_card(handle, add_to_path)
	ts.begin_resolve(handle)
	Events.tarot_choice_selected.emit(card.card_id)
	_refresh_path()
	# 立即移除已选中的效果牌，只保留候选池里的牌
	_show_cards_by_ids(ts.get_candidate_pool(), "")

	var result: Dictionary = _executor.execute(card.tarot_effect, _build_context(card.card_id))
	if not bool(result.get("ok", false)):
		Log.s("塔罗效果未生效: %s" % str(result.get("message", "")), "TAROT")
	# 跳过类效果：可视化"从牌堆抽若干张丢弃"
	var skipped: Array = result.get("skipped", [])
	if not skipped.is_empty():
		await _animate_skip(skipped)
	# 效果牌没有后续节点，结算后立即消耗为已翻开（delay_card 等效果若已清掉 current 则跳过）
	if ts.current_card_id == handle:
		ts.consume_current()
	# 效果可能改动路径（如重洗已走过的牌）
	_refresh_path()
	# 展示卡面描述（承载原剧情文本）
	if not card.description.is_empty():
		_set_hint("%s：%s" % [card.display_name, card.description])
	if str(result.get("needs_ui", "")) == TarotEffectExecutor.P_WHEEL:
		_pending_wheel_candidates = result.get("ui_data", {}).get("candidates", [])
	else:
		_pending_wheel_candidates = []
	_update_pile()
	play_resolve_vfx(card)
	Events.tarot_effect_resolved.emit(card.card_id)


## 是否有待处理的命运之轮选择
func has_pending_wheel() -> bool:
	return not _pending_wheel_candidates.is_empty()


## 执行命运之轮三选一（异步）
func run_wheel_selection() -> void:
	var ts := get_tarot_state()
	if ts == null or _pending_wheel_candidates.is_empty():
		return
	var options: Array = []
	for cid in _pending_wheel_candidates:
		var card := _find_card(str(cid))
		options.append({
			"id": str(cid),
			"label": card.display_name if card != null else str(cid),
			"desc": card.description if card != null else "",
			"enabled": true,
			"payload": str(cid),
		})
	var request := {
		"title": "命运之轮",
		"prompt": "选择一张塔罗牌立即执行，其余丢弃",
		"mode": "single",
		"min": 1,
		"max": 1,
		"cancelable": false,
		"options": options,
	}
	var result: Dictionary = await ChoiceService.request_choice(request)
	var chosen_id := ""
	if not bool(result.get("cancelled", false)):
		var payloads: Array = result.get("payloads", [])
		if not payloads.is_empty():
			chosen_id = str(payloads[0])
	_executor.apply_wheel_choice(ts, _pending_wheel_candidates, chosen_id)
	_pending_wheel_candidates = []
	_refresh_path()


## 广播节点牌选中事件
func emit_node_selected(card: TarotCard) -> void:
	if card == null:
		return
	Events.tarot_node_selected.emit(card.card_id, card.entry_node_id)


## 按 id 找牌（本关优先，再周目范围）
func find_card(card_id: String) -> TarotCard:
	return _find_card(card_id)


# =========================================================
# VFX 钩子（预留，当前空实现）
# =========================================================

func play_reveal_vfx(_card: TarotCard) -> void:
	pass


func play_select_vfx(_card: TarotCard) -> void:
	pass


func play_resolve_vfx(_card: TarotCard) -> void:
	pass


# =========================================================
# 内部实现
# =========================================================

func get_tarot_state() -> TarotState:
	if RunManager.run_state == null:
		return null
	return RunManager.run_state.tarot_state


func get_current_stage() -> TarotDeck:
	return RunManager.get_current_stage()


func _find_card(card_id: String) -> TarotCard:
	if card_id.is_empty():
		return null
	var cid := TarotState.card_id_of(card_id)
	var stage := get_current_stage()
	if stage != null:
		var c: TarotCard = stage.get_card_by_id(cid)
		if c != null:
			return c
	return RunManager.find_tarot_card_anywhere(cid)


func _build_context(source_card_id: String) -> Dictionary:
	return {
		"tarot_state": get_tarot_state(),
		"run_config": RunManager.run_state.run_config if RunManager.run_state != null else null,
		"character_stats": RunManager.character_stats,
		"source_card_id": source_card_id,
	}


func _refresh_path() -> void:
	var ts := get_tarot_state()
	if ts == null:
		return
	var cards: Array = []
	for id in ts.get_path_slots():
		var c := _find_card(id)
		if c != null:
			cards.append(c)
	_path_view.set_path(cards)
	_update_pile()


func _update_pile() -> void:
	if _pile_count == null:
		return
	var ts := get_tarot_state()
	_pile_count.text = str(ts.get_pending_count()) if ts != null else "0"
	if _pile != null:
		_pile.visible = ts != null and ts.get_pending_count() > 0


func _set_hint(text: String) -> void:
	if _hint_label != null:
		_hint_label.text = text


func _on_confirm_pressed() -> void:
	if _sm != null and _sm.current_state != null:
		_sm.current_state.on_confirm_pressed()


func _on_candidate_clicked(handle: String) -> void:
	var card := _find_card(handle)
	if card != null:
		play_select_vfx(card)
	if _sm != null and _sm.current_state != null:
		_sm.current_state.on_candidate_clicked(handle)


## 当前状态机是否仍停留在指定状态（异步回调返回后用于防止旧协程覆盖新状态）
func is_state_current(state) -> bool:
	return _sm != null and _sm.current_state == state


## 跳过动画：从牌堆抽出若干张，向下飞出并淡出（表示丢弃）
func _animate_skip(card_ids: Array) -> void:
	var pile_center := _pile.global_position + _pile.size * 0.5 if _pile != null else Vector2(1815, 810)
	for i in range(card_ids.size()):
		var card := _find_card(str(card_ids[i]))
		var temp := TextureRect.new()
		temp.texture = card.art_texture if card != null else BACK_TEXTURE
		temp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		temp.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		temp.size = TarotCandidateView.CARD_SIZE
		temp.position = pile_center - temp.size * 0.5
		temp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(temp)
		var target := pile_center + Vector2(40, 200)   # 向右下飞出，示意丢弃
		var delay := i * 0.12
		var tw := create_tween().set_parallel(true)
		tw.tween_property(temp, "position", target, 0.38).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.tween_property(temp, "modulate:a", 0.0, 0.38).set_delay(delay)
		tw.chain().tween_callback(temp.queue_free)
	var total := 0.38 + maxf(0.0, card_ids.size() - 1) * 0.12 + 0.06
	await get_tree().create_timer(total).timeout


## 抽牌动画：把指定 id 列表从右下牌堆飞入候选槽（从 start_slot 开始）
func _animate_cards_to_slots(ids: Array, start_slot: int) -> void:
	if ids.is_empty():
		return
	var pile_center := _pile.global_position + _pile.size * 0.5 if _pile != null else Vector2(1815, 810)
	for j in range(ids.size()):
		var slot := start_slot + j
		var card := _find_card(str(ids[j]))
		var temp := TextureRect.new()
		temp.texture = card.art_texture if card != null else BACK_TEXTURE
		temp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		temp.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		temp.size = TarotCandidateView.CARD_SIZE
		temp.position = pile_center - temp.size * 0.5
		temp.modulate.a = 0.85
		temp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(temp)
		var target := _candidate_view.get_slot_global_center(slot) - temp.size * 0.5
		var delay := j * 0.09
		var tw := create_tween().set_parallel(true)
		tw.tween_property(temp, "position", target, 0.34).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(temp, "modulate:a", 1.0, 0.34).set_delay(delay)
		tw.chain().tween_callback(temp.queue_free)
	var total := 0.34 + maxf(0.0, ids.size() - 1) * 0.09 + 0.06
	await get_tree().create_timer(total).timeout


## 仅按句柄列表显示候选（无飞入动画），用于保留旧候选
func _show_cards_by_ids(handles: Array, priority_handle: String) -> void:
	var cards: Array = []
	for h in handles:
		cards.append(_find_card(str(h)))
	_candidate_view.set_cards(cards, handles, priority_handle)
