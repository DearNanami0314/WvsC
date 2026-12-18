class_name HandCardComponent
extends Node

# =========================================================
# 手牌结算组件 (Demo 0.7)
# 职责：玩家受伤的规则编排 —— 算选项 / 死亡判定 / 请求选择 / 应用结算
#       不合并 HandManager/DeckManager，只协调它们 + EffectStack + ChoiceService
# 挂载：BattleController._init_relics() 中 new + add_child 到 player_controller
# 依赖：hand_manager, deck_manager, effect_stack
#
# 选项1规则：整额单选，目标堆需 >= amount 张才可选；无单堆可承受 → 死亡
# 二级选牌：选"弃手牌"/"销毁弃牌堆"后，再多选 N 张具体的牌
# =========================================================

const DiscardCardsScript := preload("res://Core/Effects/discard_cards_effect.gd")
const DrawDiscardScript := preload("res://Core/Effects/discard_from_draw_effect.gd")
const DestroySelectedScript := preload("res://Core/Effects/destroy_selected_effect.gd")

var _hand_manager: Node
var _deck_manager: Node
var _effect_stack: EffectStack


func setup(hand_manager: Node, deck_manager: Node, effect_stack: EffectStack) -> void:
	_hand_manager = hand_manager
	_deck_manager = deck_manager
	_effect_stack = effect_stack


## 玩家受伤结算（协程）：算选项 → 死亡判定 → 一级选 → 二级选牌 → 结算
## 调用方（BattleAPI）需 await
func absorb_damage_async(source: String, amount: int) -> void:
	if amount <= 0:
		return
	if _hand_manager == null or _deck_manager == null or _effect_stack == null:
		push_warning("[HandCardComponent] 依赖未注入")
		return

	var hand_n: int = _hand_manager.get_card_count()
	var draw_n: int = _deck_manager.draw_pile.size()
	var discard_n: int = _deck_manager.discard_pile.size()

	var can_hand := hand_n >= amount
	var can_draw := draw_n >= amount
	var can_discard := discard_n >= amount

	# 死亡判定：无单堆可承受
	if not (can_hand or can_draw or can_discard):
		_append_log("无单堆可承受 %d 点 (手=%d 就绪=%d 弃=%d) → 死亡" % [amount, hand_n, draw_n, discard_n])
		_emit_player_died()
		return

	# 一级选择：弃手牌 / 弃就绪堆 / 销毁弃牌堆
	var l1_request := {
		"title": "受到 %d 点伤害" % amount,
		"prompt": "选择承受方式",
		"mode": "single", "min": 1, "max": 1, "cancelable": false,
		"options": [
			{"id": "discard_hand", "label": "弃置手牌 (%d/%d)" % [amount, hand_n], "enabled": can_hand, "payload": null},
			{"id": "discard_draw", "label": "弃置就绪堆 (%d/%d)" % [amount, draw_n], "enabled": can_draw, "payload": null},
			{"id": "destroy_discard", "label": "销毁弃牌堆 (%d/%d) 永久" % [amount, discard_n], "enabled": can_discard, "payload": null},
		],
	}

	var l1_result: Dictionary = await ChoiceService.request_choice(l1_request)
	if l1_result.get("cancelled", false):
		_append_log("受伤选择被取消（不应发生，强制选第一可用）")
		return
	var l1_ids: Array = l1_result.get("ids", [])
	if l1_ids.is_empty():
		return
	var choice: String = str(l1_ids[0])

	# 伤害结算可能正发生在 EffectStack.resolve_all 内部（如敌方多段技能）：
	# 把本次选择的弃牌/销毁效果压入优先栈并立即结算（插队），不受普通栈重入守卫影响。
	var ctx := {
		"hand_manager": _hand_manager,
		"deck_manager": _deck_manager,
		"effect_stack": _effect_stack,
		"source": source,
	}

	match choice:
		"discard_draw":
			# 就绪堆顶 N 张，无需二级选
			var e = DrawDiscardScript.new()
			e.setup({"amount": amount})
			_effect_stack.push_priority(e, ctx)
		"discard_hand":
			# 手牌区点选高亮（复用弃牌阶段交互）
			var picked: Array = await _pick_cards(_hand_manager.get_cards(), amount, "选择要弃置的手牌", "hand_select")
			ctx["cards"] = picked
			var e = DiscardCardsScript.new()
			_effect_stack.push_priority(e, ctx)
		"destroy_discard":
			# 弃牌堆的牌不在手牌区，用弹窗列表选
			var picked: Array = await _pick_cards(_deck_manager.discard_pile, amount, "选择要销毁的弃牌（永久）", "overlay")
			ctx["cards"] = picked
			var e = DestroySelectedScript.new()
			_effect_stack.push_priority(e, ctx)
		_:
			return

	await _effect_stack.resolve_priority()
	_append_log("受伤结算完成: choice=%s, amount=%d" % [choice, amount])


## 二级多选：从 card_pool 中选 count 张牌
## ui_mode: "hand_select"(手牌区点选) | "overlay"(弹窗列表)
func _pick_cards(card_pool: Array, count: int, title: String, ui_mode: String = "overlay") -> Array:
	var options: Array = []
	for i in range(card_pool.size()):
		var card = card_pool[i]
		var label := "?"
		if card and card.has_method("get_short_text"):
			label = card.get_short_text()
		options.append({
			"id": "card_%d" % i,
			"label": label,
			"enabled": true,
			"payload": card,
		})

	var request := {
		"title": title,
		"prompt": "需选择 %d 张" % count,
		"mode": "multi", "min": count, "max": count, "cancelable": false,
		"ui": ui_mode,
		"options": options,
	}

	var result: Dictionary = await ChoiceService.request_choice(request)
	return result.get("payloads", [])


func _emit_player_died() -> void:
	var events := _get_events()
	if events:
		events.append_battle_log("玩家牌库枯竭，战斗失败", "DEATH")
		if events.has_signal("player_died"):
			events.player_died.emit()


func _get_events() -> Node:
	var ml := Engine.get_main_loop()
	if ml == null: return null
	var root: Node = ml.get("root") as Node
	if root == null: return null
	if root.has_node("Events"): return root.get_node("Events")
	return null


func _append_log(message: String, category: String = "DAMAGE") -> void:
	var events := _get_events()
	if events and events.has_method("append_battle_log"):
		events.append_battle_log(message, category)