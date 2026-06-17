class_name PlayerLifeComponent
extends "res://Core/Components/life_component.gd"

# =========================================================
# 玩家生命组件 (Demo 0.7)
# 职责：take_damage() 压入 DamageChoiceEffect 到 EffectStack
#       DamageChoiceEffect 内部执行三选一策略
# 依赖：注入 HandManager + DeckManager + EffectStack
# =========================================================

const DamageChoiceScript := preload("res://Core/Effects/damage_choice_effect.gd")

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

	# 构建上下文，压入单一 DamageChoiceEffect
	# DamageChoiceEffect 内部执行三选一策略（手牌→就绪堆→弃牌堆销毁）
	var ctx := {
		"hand_manager": hand_manager,
		"deck_manager": deck_manager,
		"effect_stack": effect_stack,
		"source": source,
	}

	var effect: BaseEffect = DamageChoiceScript.new()
	effect.setup({"amount": amount})
	effect_stack.push(effect, ctx)
	effect_stack.resolve_all()

	print("[PlayerLifeComponent] 受伤 %d 点，DamageChoiceEffect 已结算, source=%s" % [amount, source])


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