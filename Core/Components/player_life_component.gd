class_name PlayerLifeComponent
extends "res://Core/Components/life_component.gd"

# =========================================================
# 玩家生命组件 (Demo 0.7)
# 职责：非交互式伤害的兜底结算（DOT/中毒/测试）—— 自动从手牌弃置
#       交互式三选一由 HandCardComponent 负责（敌方攻击走 BattleAPI.player_take_damage_async）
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

## 非交互式伤害兜底：自动从手牌弃置 N 张（DOT/测试场景）
## 交互式三选一不走这里，走 HandCardComponent.absorb_damage_async()
func take_damage(amount: int, source: String) -> void:
	if amount <= 0:
		return
	if hand_manager == null or deck_manager == null or effect_stack == null:
		return

	var ctx := {
		"hand_manager": hand_manager,
		"deck_manager": deck_manager,
		"source": source,
	}
	for _i in range(amount):
		var e: BaseEffect = DiscardEffectScript.new()
		e.setup({"amount": 1, "source": "dot:" + source})
		effect_stack.push(e, ctx)
	await effect_stack.resolve_all()

	Log.d("[PlayerLifeComponent] 非交互受伤 %d 点（自动弃手牌）, source=%s" % [amount, source])


func heal(amount: int) -> int:
	if amount <= 0 or deck_manager == null:
		return 0

	# 从弃牌堆最底部（最早进入的牌）取 X 张，洗混后放就绪牌堆底部
	var moved := 0
	var picked_cards: Array = []
	while moved < amount and not deck_manager.discard_pile.is_empty():
		var card = deck_manager.discard_pile.pop_front()
		picked_cards.append(card)
		moved += 1

	if picked_cards.size() > 1:
		RunManager.shuffle_array(picked_cards)

	for card in picked_cards:
		deck_manager.draw_pile.append(card)

	if deck_manager.has_method("_update_deck_count"):
		deck_manager._update_deck_count()

	Log.d("[PlayerLifeComponent] 治疗: moved=%d" % moved)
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