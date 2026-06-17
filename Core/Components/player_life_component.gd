class_name PlayerLifeComponent
extends "res://Core/Components/life_component.gd"

# =========================================================
# 玩家生命组件 (Demo 0.9)
# 职责：take_damage() 构建 DiscardEffect 压入 EffectStack
#       手牌不足时触发 died → Events.player_died
# 依赖：注入 HandManager + DeckManager + EffectStack
# =========================================================

const DiscardEffectScript := preload("res://Core/Effects/discard_effect.gd")

# -------------------------
# 运行时变量
# -------------------------
var hand_manager: Node
var deck_manager: Node
var effect_stack: EffectStack


# =========================================================
# 依赖注入
# =========================================================

func setup(hm: Node, dm: Node, stack: EffectStack) -> void:
	hand_manager = hm
	deck_manager = dm
	effect_stack = stack


# =========================================================
# 公开接口（重写基类）
# =========================================================

func take_damage(amount: int, source: String) -> void:
	if amount <= 0:
		return
	if hand_manager == null or deck_manager == null or effect_stack == null:
		return

	var hand_before: int = hand_manager.get_card_count()

	# 死亡判定：手牌不足
	if hand_before < amount:
		print("[PlayerLifeComponent] 手牌不足: hand=%d, damage=%d → 死亡" % [hand_before, amount])
		_emit_death(source)
		Events.append_battle_log("玩家手牌枯竭，战斗失败")
		Events.player_died.emit()
		return

	# 构建 DiscardEffect 列表，每张牌一个效果
	var ctx := {
		"hand_manager": hand_manager,
		"deck_manager": deck_manager,
		"source": source,
	}

	var effects: Array[BaseEffect] = []
	for _i in range(amount):
		var e: BaseEffect = DiscardEffectScript.new()
		e.setup({"amount": 1, "source": "damage:" + source})
		effects.append(e)

	# 逆序压入 EffectStack
	for i in range(effects.size() - 1, -1, -1):
		effect_stack.push(effects[i], ctx)

	print("[PlayerLifeComponent] 受伤弃牌: %d 张压入栈, source=%s" % [amount, source])


func heal(amount: int) -> int:
	if amount <= 0 or deck_manager == null:
		return 0

	var moved := 0
	while moved < amount and not deck_manager.discard_pile.is_empty():
		var card = deck_manager.discard_pile.pop_back()
		deck_manager.draw_pile.append(card)
		moved += 1

	if deck_manager.has_method("_update_deck_count"):
		deck_manager._update_deck_count()

	print("[PlayerLifeComponent] 治疗: moved=%d" % moved)
	var events := _get_events()
	if events and events.has_signal("heal_applied"):
		events.heal_applied.emit(amount, moved)
	return moved


func is_dead() -> bool:
	return false


# =========================================================
# 内部实现
# =========================================================

func _get_events() -> Node:
	var ml := Engine.get_main_loop()
	if ml == null: return null
	var root: Node = ml.get("root") as Node
	if root == null: return null
	if root.has_node("Events"): return root.get_node("Events")
	return null