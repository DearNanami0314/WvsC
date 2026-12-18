class_name StatEffect
extends Resource

# =========================================================
# 探索效果 (Demo 1.0)
# 职责：打包一组对 CharacterStats 的直接修改
#   - 由 ExploreNodeBase.on_enter_effect / on_exit_effect 引用
#   - 由 ExploreOption.effect 引用
#   - apply() 直接操作 CharacterStats 实例，不走战斗 EffectStack
#
# 设计依据：CharacterStats 已有 add_gold / add_flag / heal_outside_combat
# 等接口，探索效果就是调用这些方法，无需单独的效果类体系。
# =========================================================

const CardTransformScript := preload("res://Core/Cards/card_transform.gd")

# -------------------------
# 经济
# -------------------------
## 金币变化（正=获得，负=消耗）
@export var gold_change: int = 0

# -------------------------
# 生命
# -------------------------
## 跨战斗治疗量
@export var heal_amount: int = 0
## 跨战斗承伤量（从 current_hp 扣减）
@export var damage_amount: int = 0

# -------------------------
# 牌堆
# -------------------------
## 向就绪牌堆添加的卡牌（自动包装为 CardInstance）
@export var add_cards: Array[CardData] = []
## 从就绪牌堆顶弃置到弃牌堆的张数
@export var discard_from_draw: int = 0
## 随机销毁的卡牌张数（永久移出游戏，优先就绪牌堆）
@export var destroy_random_cards: int = 0

# -------------------------
# 标记
# -------------------------
## 设置的角色标记
@export var set_flags: PackedStringArray = PackedStringArray()
## 设置的角色标记数值（name → int）
@export var set_flag_values: Dictionary = {}

# -------------------------
# 修正器
# -------------------------
## 属性修正 {key: value}，value 会被转为 float
@export var add_modifiers: Dictionary = {}

# -------------------------
# 持续性战斗前置状态
# -------------------------
## 添加持续性战斗前置状态 {status_id: stacks}，每次战斗开始时自动施加
## 例: {"divine_shield": 1} → 每次战斗开始获得 1 层闪避
@export var add_pre_battle_statuses: Dictionary = {}

# -------------------------
# 休息区
# -------------------------
## 是否算作“休息区”：会清理所有 until_rest 的变牌
@export var is_rest: bool = false

# -------------------------
# 天气 / 场地
# -------------------------
## 设置天气（写入 RunState，跨战斗保留）
@export var set_weather: EnvironmentData = null
## 设置场地（写入 RunState，跨战斗保留）
@export var set_field: EnvironmentData = null
## 持续时间；-2 = 使用 EnvironmentData.default_duration
@export var environment_duration: int = -2
## replace / refresh / extend
@export var environment_mode: String = "replace"


# =========================================================
# 公开接口
# =========================================================

## 将本效果应用到 CharacterStats 实例
func apply(stats: CharacterStats) -> void:
	if stats == null:
		push_error("[StatEffect] apply: stats 为空")
		return

	# 经济
	if gold_change > 0:
		stats.add_gold(gold_change)
	elif gold_change < 0:
		stats.spend_gold(-gold_change)

	# 生命
	if heal_amount > 0:
		stats.heal_outside_combat(heal_amount)
	if damage_amount > 0:
		stats.take_damage_outside_combat(damage_amount)

	# 牌堆
	if discard_from_draw > 0:
		_discard_from_draw(stats, discard_from_draw)
	if destroy_random_cards > 0:
		stats.destroy_random_cards(destroy_random_cards)
	for card in add_cards:
		if card == null:
			continue
		var inst := CardInstance.from_template(card)
		if inst:
			stats.add_card_to_draw_pile(inst)

	# 标记
	for flag in set_flags:
		stats.add_flag(flag)
	for key in set_flag_values.keys():
		stats.set_flag(str(key), int(set_flag_values[key]))

	# 修正器
	for key in add_modifiers:
		stats.add_modifier(key, float(add_modifiers[key]))

	# 持续性战斗前置状态
	for status_id in add_pre_battle_statuses:
		var stacks: int = int(add_pre_battle_statuses[status_id])
		stats.add_pre_battle_status(status_id, stacks)

	# 休息区：清理 until_rest 的变牌
	if is_rest:
		stats.on_rest()

	# 天气 / 场地：写入周目状态，跨战斗保留
	if (set_weather != null or set_field != null) and RunManager.run_state != null:
		if set_weather != null:
			RunManager.run_state.set_environment(
				EnvironmentData.Kind.WEATHER, set_weather.id,
				environment_duration, environment_mode, "event"
			)
		if set_field != null:
			RunManager.run_state.set_environment(
				EnvironmentData.Kind.FIELD, set_field.id,
				environment_duration, environment_mode, "event"
			)


## 是否为空效果（无任何修改）
func is_empty() -> bool:
	return gold_change == 0 \
		and heal_amount == 0 \
		and damage_amount == 0 \
		and add_cards.is_empty() \
		and discard_from_draw == 0 \
		and destroy_random_cards == 0 \
		and set_flags.is_empty() \
		and set_flag_values.is_empty() \
		and add_modifiers.is_empty() \
		and add_pre_battle_statuses.is_empty() \
		and not is_rest \
		and set_weather == null \
		and set_field == null


# =========================================================
# 内部实现
# =========================================================

func _discard_from_draw(stats: CharacterStats, amount: int) -> void:
	for i in range(amount):
		if stats.draw_pile.is_empty():
			break
		var card = stats.draw_pile.pop_front()
		if card is CardInstance:
			# 战斗外没有 DeckManager，直接执行“进入弃牌堆”的过期
			card.expire_duration(CardTransformScript.Duration.UNTIL_DISCARD)
		stats.discard_pile.append(card)
