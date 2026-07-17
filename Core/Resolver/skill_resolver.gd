class_name SkillResolver
extends RefCounted

const PhaseScript := preload("res://Core/Turn/phase.gd")
const PATTERN_TYPES_SCRIPT := preload("res://Core/Pattern/pattern_types.gd")
const EFFECT_STACK_SCRIPT := preload("res://Core/Resolver/effect_stack.gd")
const SKILL_SCRIPT := preload("res://CustomResources/skill_data.gd")
const SKILL_SINGLE_SPADE := preload("res://Data/Skills/single_spade.tres")
const SKILL_SINGLE_HEART := preload("res://Data/Skills/single_heart.tres")
const SKILL_SINGLE_CLUB := preload("res://Data/Skills/single_club.tres")
const SKILL_SINGLE_DIAMOND := preload("res://Data/Skills/single_diamond.tres")
const SKILL_PAIR_SCRIPT := preload("res://Data/Skills/merlin_pair_heal.tres")
const SKILL_THREE_SCRIPT := preload("res://Data/Skills/three_great_bash.tres")
const SKILL_STRAIGHT_SCRIPT := preload("res://Data/Skills/merlin_straight_dmg.tres")
const SKILL_FLUSH_SCRIPT := preload("res://Data/Skills/merlin_flush_shield.tres")
const SKILL_FULL_HOUSE_SCRIPT := preload("res://Data/Skills/full_house_iron_assault.tres")
const SKILL_FOUR_KIND_SCRIPT := preload("res://Data/Skills/four_kind_ruin_fist.tres")


# =========================================================
# 技能结算器 (Demo 0.6)
# 职责：按"牌型 → Skill.create_effects() → EffectStack LIFO"链路结算
# =========================================================

var effect_stack: EffectStack = EFFECT_STACK_SCRIPT.new()
var _skill_database: Dictionary = {
	PATTERN_TYPES_SCRIPT.Type.PAIR: SKILL_PAIR_SCRIPT,
	PATTERN_TYPES_SCRIPT.Type.THREE_OF_A_KIND: SKILL_THREE_SCRIPT,
	PATTERN_TYPES_SCRIPT.Type.STRAIGHT: SKILL_STRAIGHT_SCRIPT,
	PATTERN_TYPES_SCRIPT.Type.FLUSH: SKILL_FLUSH_SCRIPT,
	PATTERN_TYPES_SCRIPT.Type.FULL_HOUSE: SKILL_FULL_HOUSE_SCRIPT,
	PATTERN_TYPES_SCRIPT.Type.FOUR_OF_A_KIND: SKILL_FOUR_KIND_SCRIPT,
}

var _single_skills: Dictionary = {
	CardData.Suit.SPADE: SKILL_SINGLE_SPADE,
	CardData.Suit.HEART: SKILL_SINGLE_HEART,
	CardData.Suit.CLUB: SKILL_SINGLE_CLUB,
	CardData.Suit.DIAMOND: SKILL_SINGLE_DIAMOND,
}


# 批量结算已打出的牌
# 返回值用于 UI/规则层读取稳定结构
func resolve_played_cards(cards: Array, pattern_type: int, context: Dictionary = {}) -> Array:
	var results: Array = []
	if cards.is_empty():
		return results

	Log.d("[SkillResolver] 开始结算：数量=%d, 牌型=%s" % [cards.size(), PATTERN_TYPES_SCRIPT.to_text(pattern_type)])
	var events_bus: Node = _get_events_bus()
	if events_bus:
		events_bus.skill_resolve_started.emit(cards.duplicate(), pattern_type)

	var skill: Resource = get_skill_for_pattern(pattern_type, cards)
	var skill_name_val = skill.get("skill_name") if skill else null
	var skill_name: String = str(skill_name_val) if skill_name_val != null else "Unknown"
	var pattern_text = PATTERN_TYPES_SCRIPT.to_text(pattern_type)
	var target_type: String = skill.get_target_type_key() if skill and skill.has_method("get_target_type_key") else "none"
	var targets = _resolve_targets(target_type, context)

	# 构建效果上下文（targets + 原有 context）
	var effect_context := context.duplicate()
	effect_context["targets"] = targets
	effect_context["skill_name"] = skill_name
	effect_context["pattern_type"] = pattern_type
	effect_context["source_node"] = context.get("player_controller")
	# 技能由玩家打出 → 释放者侧别固定为 PLAYER
	# （未来敌方技能系统接入时，敌方 SkillResolver 传 ENEMY）
	effect_context["caster_side"] = PhaseScript.Side.PLAYER

	# 数据驱动：Skill → create_effects() → 逆序压入 EffectStack
	var effects: Array[BaseEffect] = []
	if skill and skill.has_method("create_effects"):
		effects = skill.create_effects()
	var total_damage := _calc_total_damage(effects)

	# 钩子2（被动型JQK）：非单张牌型时，扫描被动牌收集额外效果
	var before_effects: Array = []
	var after_effects: Array = []
	if pattern_type != PATTERN_TYPES_SCRIPT.Type.SINGLE:
		_collect_passive_trigger_effects(cards, before_effects, after_effects)

	# LIFO 压栈：后压先弹。顺序 = BEFORE触发 → 主技能 → AFTER触发
	# 所以压入顺序相反：先压 AFTER，再压主技能，最后压 BEFORE
	for i in range(after_effects.size() - 1, -1, -1):
		effect_stack.push(after_effects[i], effect_context)

	for i in range(effects.size() - 1, -1, -1):
		effect_stack.push(effects[i], effect_context)

	for i in range(before_effects.size() - 1, -1, -1):
		effect_stack.push(before_effects[i], effect_context)

	# LIFO 结算：支持结算中动态压入连锁效果
	effect_stack.resolve_all()

	# 构建结果快照
	var effect_results: Array = []
	for effect in effects:
		var amount: int = int(effect.params.get("amount", 0))
		effect_results.append({
			"type": effect.get_script().resource_path.get_file().trim_suffix(".gd"),
			"amount": amount,
		})

	Log.d("[SkillResolver] Detected %s, Triggered %s, Effects=%d, TotalDamage=%d" % [
		pattern_text,
		skill_name,
		effect_results.size(),
		total_damage,
	])

	var result = {
		"skill_id": skill.id,
		"pattern_type": pattern_type,
		"pattern_text": pattern_text,
		"target_type": target_type,
		"skill_name": skill_name,
		"damage": total_damage,
		"effects": effect_results,
		"cards": cards.duplicate(),
	}
	results.append(result)

	if events_bus:
		events_bus.skill_resolved.emit(pattern_type, skill_name, total_damage, cards.duplicate())
		# 简易日志：技能结算完成 — 玩家视角关键事件
		Log.s("技能：%s（%s）→ 伤害 %d" % [skill_name, pattern_text, total_damage], "SKILL")

	if events_bus:
		events_bus.skill_resolve_finished.emit(cards.duplicate(), pattern_type, results.duplicate(true))
	Log.d("[SkillResolver] 结算完成：数量=%d, 牌型=%s" % [cards.size(), PATTERN_TYPES_SCRIPT.to_text(pattern_type)])
	return results


func get_skill_for_pattern(pattern_type: int, cards: Array = []) -> Resource:
	# 单张按花色匹配
	if pattern_type == PATTERN_TYPES_SCRIPT.Type.SINGLE and not cards.is_empty():
		var card: CardData = cards[0] as CardData
		if card and _single_skills.has(card.suit):
			return _single_skills[card.suit]

	if _skill_database.has(pattern_type):
		return _skill_database[pattern_type]

	var unknown_skill: Skill = SKILL_SCRIPT.new()
	unknown_skill.id = "unknown_skill"
	unknown_skill.skill_name = "Unknown Skill"
	unknown_skill.target_type = Skill.TargetType.NONE
	unknown_skill.effects = []
	return unknown_skill


## 按技能名或 id 查找 Skill（指令系统用）
func find_skill_by_name(skill_name: String) -> Skill:
	# 搜索牌型技能数据库
	for skill in _skill_database.values():
		if skill and (skill.skill_name == skill_name or skill.id == skill_name):
			return skill
	# 搜索单张花色技能
	for skill in _single_skills.values():
		if skill and (skill.skill_name == skill_name or skill.id == skill_name):
			return skill
	return null


## 钩子2（被动型JQK）：扫描被选中的牌，按时机收集额外效果
## before/after 为出参数组，收集对应时机的 BaseEffect 实例
func _collect_passive_trigger_effects(cards: Array, before: Array, after: Array) -> void:
	for card in cards:
		var cd := card as CardData
		if cd == null or cd.special == null:
			continue
		if not cd.special.has_trigger():
			continue
		var seq_effects: Array = cd.special.trigger_sequence.create_effects()
		if cd.special.trigger_timing == CardSpecialData.TriggerTiming.BEFORE_PATTERN:
			before.append_array(seq_effects)
		else:
			after.append_array(seq_effects)


func _calc_total_damage(effects: Array[BaseEffect]) -> int:
	var total := 0
	for effect in effects:
		if effect == null:
			continue
		var script_path: String = effect.get_script().resource_path
		if script_path.ends_with("damage_effect.gd"):
			total += int(effect.params.get("amount", 0))
	return total


func _resolve_targets(target_type: String, context: Dictionary) -> Array:
	match target_type:
		"self":
			var player_controller = context.get("player_controller")
			return [player_controller] if player_controller != null else []
		"player":
			var player_controller = context.get("player_controller")
			return [player_controller] if player_controller != null else []
		"single_enemy":
			var enemy_target = context.get("enemy_target")
			if enemy_target != null:
				return [enemy_target]
			# 无指定目标 → 自动选第一个活着的敌人
			var auto_target = _find_first_living_enemy()
			if auto_target:
				Log.d("[SkillResolver] 自动选择目标: %s" % auto_target.name)
				return [auto_target]
			return []
		"all_enemies":
			var enemy_targets = context.get("enemy_targets", [])
			return enemy_targets if enemy_targets is Array else []
		_:
			return []


## 从场景树查找第一个活着的敌人节点
func _find_first_living_enemy() -> Node:
	var ml = Engine.get_main_loop()
	if ml == null:
		return null
	var root = ml.get("root") as Node
	if root == null:
		return null
	var battle = root.get_node_or_null("Battle")
	if battle == null:
		return null
	var container = battle.get_node_or_null("BattlefieldLayer/EnemyContainer")
	if container == null:
		return null
	for child in container.get_children():
		var life = child.get_node_or_null("LifeComponent") as LifeComponent
		if life and not life.is_dead():
			return child
	return null


func _get_events_bus() -> Node:
	var main_loop := Engine.get_main_loop()
	if main_loop == null:
		return null

	var root: Node = main_loop.get("root") as Node
	if root == null:
		return null

	if root.has_node("Events"):
		return root.get_node("Events")

	return null
