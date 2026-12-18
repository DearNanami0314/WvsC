class_name BattleQuery
extends RefCounted

# =========================================================
# 战场信息查询（只读）
# 职责：为条件表达式（ConditionEvaluator 的 info 输入）提供扁平事实快照
# 约定：
#   - 纯只读：不修改任何状态、不发信号
#   - 所有缺失值一律返回 0 / false，绝不返回 null
#     （Expression 里 null 参与比较会执行失败，随后被当成 false 静默吞掉）
#   - 所有函数接收效果运行时 context，自行解析节点
#   - 不做缓存：快照每次现算（敌人 <=5、手牌 <=10，开销可忽略）
# =========================================================

## info 中保证存在的标量事实（同时用于文档与导入期校验）
const FACTS: Array[String] = [
	"target_hp", "target_max_hp", "target_block", "target_dead",
	"caster_hp", "caster_max_hp", "caster_block", "caster_dead",
	"enemy_count", "lowest_enemy_hp", "highest_enemy_hp",
	"same_type_enemy_count",
	"hand_size", "draw_pile_size", "discard_pile_size", "deck_total",
	"gold", "turn_number", "repeat_count",
	"cards_played_this_turn", "skills_used_this_turn",
	"cards_drawn_this_turn", "cards_discarded_this_turn",
	"damage_dealt_this_turn", "damage_taken_this_turn",
	"heal_this_turn", "block_gained_this_turn",
	"draw_pile_size_last_turn_end", "draw_pile_gap_last_turn", "target_might_count",
	"weather_id", "weather_remaining", "field_id", "field_remaining",
]

## 拍平成 target_<id> / caster_<id> 的状态（缺失一律 0）
const FLAT_STATUSES: Array[String] = [
	"poison", "vulnerable", "thorns", "strength", "vigor",
	"divine_shield", "fraying", "pressure", "suppress", "berserk", "avalon_protection",
]


# =========================================================
# 快照
# =========================================================

static func snapshot(context: Dictionary) -> Dictionary:
	var target = main_target(context)
	var caster = context.get("source_node")

	var alive: Array = []
	for e in enemy_nodes(context):
		if not is_dead(e):
			alive.append(e)

	var log := battle_log_of(context)
	var played := 0
	var skills_used := 0
	var drawn := 0
	var discarded := 0
	var dmg_dealt := 0
	var dmg_taken := 0
	var healed := 0
	var blocked := 0
	var saved_draw := -1
	if log != null:
		played = log.count_this_turn("card_played")
		skills_used = log.count_this_turn("skill_used")
		drawn = log.sum_this_turn("cards_drawn", "count")
		# card_discarded 里 reason == "played" 的是"打出"，不算弃牌
		discarded = log.count_this_turn("card_discarded") \
			- log.count_this_turn_where("card_discarded", "reason", "played")
		dmg_dealt = log.sum_this_turn("damage_dealt", "final_amount")
		healed = log.sum_this_turn("heal", "actual")
		blocked = log.sum_this_turn("block_added", "amount")
		if not log.player_name.is_empty():
			dmg_taken = log.sum_this_turn_where("damage_dealt", "target", log.player_name, "final_amount")
		var te := log.last_turn_end()
		if not te.is_empty():
			saved_draw = int((te.get("params", {}) as Dictionary).get("draw_pile_size", -1))

	var cur_draw := pile_size(context, "draw_pile")
	var draw_gap := maxi(saved_draw - cur_draw, 0) if saved_draw >= 0 else 0

	var env = environment_state(context)
	var weather_id := ""
	var weather_remaining := -1
	var field_id := ""
	var field_remaining := -1
	if env != null:
		weather_id = str(env.active_id(EnvironmentData.Kind.WEATHER))
		weather_remaining = int(env.remaining(EnvironmentData.Kind.WEATHER))
		field_id = str(env.active_id(EnvironmentData.Kind.FIELD))
		field_remaining = int(env.remaining(EnvironmentData.Kind.FIELD))

	var info := {
		"target_hp": hp(target),
		"target_max_hp": max_hp_of(target),
		"target_block": block(target),
		"target_dead": is_dead(target),
		"caster_hp": hp(caster),
		"caster_max_hp": max_hp_of(caster),
		"caster_block": block(caster),
		"caster_dead": is_dead(caster),
		"enemy_count": alive.size(),
		"same_type_enemy_count": same_type_enemy_count(context),
		"lowest_enemy_hp": _lowest_hp(alive),
		"highest_enemy_hp": _highest_hp(alive),
		"hand_size": hand_size(context),
		"draw_pile_size": pile_size(context, "draw_pile"),
		"discard_pile_size": pile_size(context, "discard_pile"),
		"deck_total": deck_total(context),
		"gold": gold(context),
		"turn_number": turn_number(context),
		"repeat_count": int(context.get("repeat_count", 0)),
		"cards_played_this_turn": played,
		"skills_used_this_turn": skills_used,
		"cards_drawn_this_turn": drawn,
		"cards_discarded_this_turn": discarded,
		"damage_dealt_this_turn": dmg_dealt,
		"damage_taken_this_turn": dmg_taken,
		"heal_this_turn": healed,
		"block_gained_this_turn": blocked,
		"draw_pile_size_last_turn_end": maxi(saved_draw, 0),
		"draw_pile_gap_last_turn": draw_gap,
		"target_might_count": target_might_count(context),
		"weather_id": weather_id,
		"weather_remaining": weather_remaining,
		"field_id": field_id,
		"field_remaining": field_remaining,
	}

	for sid in FLAT_STATUSES:
		info["target_" + sid] = stacks(target, sid)
		info["caster_" + sid] = stacks(caster, sid)

	return info


## 校验某个 info 字段名是否存在（供导入期校验）
static func is_valid_fact(key: String) -> bool:
	if FACTS.has(key):
		return true
	for prefix in ["target_", "caster_"]:
		if key.begins_with(prefix):
			return FLAT_STATUSES.has(key.substr(prefix.length()))
	return false


# =========================================================
# 节点解析
# =========================================================

## 当前施法者同 type 的存活怪物数量（含自身）
static func same_type_enemy_count(context: Dictionary) -> int:
	var self_ctrl = context.get("enemy_controller")
	if self_ctrl == null:
		var source = context.get("source_node")
		if source is Node:
			self_ctrl = (source as Node).get_node_or_null("EnemyController")
	var self_type := _enemy_type(self_ctrl)
	if self_type.is_empty():
		return 0

	var count := 0
	for ctrl in enemy_nodes(context):
		if is_dead(ctrl):
			continue
		if _enemy_type(ctrl) == self_type:
			count += 1
	return count


## 指定 id 的存活敌人节点（EnemyController 的父节点）
static func enemies_by_id(context: Dictionary, enemy_id: String) -> Array:
	var out: Array = []
	if enemy_id.is_empty():
		return out
	for ctrl in enemy_nodes(context):
		if is_dead(ctrl):
			continue
		if not ctrl.has_method("get_enemy_data"):
			continue
		var data = ctrl.get_enemy_data()
		if data != null and str(data.id) == enemy_id:
			var owner_node: Node = ctrl.get_parent()
			if owner_node != null:
				out.append(owner_node)
	return out


## 指定 id 的存活敌人数量
static func count_enemies_by_id(context: Dictionary, enemy_id: String) -> int:
	return enemies_by_id(context, enemy_id).size()


## 当前施法者同 type 的存活怪物（按 BattleController 顺序），可排除自身
static func same_type_enemies(context: Dictionary, exclude_self: bool = true) -> Array:
	var self_ctrl = context.get("enemy_controller")
	if self_ctrl == null:
		var source = context.get("source_node")
		if source is Node:
			self_ctrl = (source as Node).get_node_or_null("EnemyController")
	var self_type := _enemy_type(self_ctrl)
	if self_type.is_empty():
		return []

	var out: Array = []
	for ctrl in enemy_nodes(context):
		if is_dead(ctrl):
			continue
		if exclude_self and ctrl == self_ctrl:
			continue
		if _enemy_type(ctrl) == self_type:
			out.append(ctrl)
	return out


static func _enemy_type(ctrl) -> String:
	if ctrl == null or not ctrl.has_method("get_enemy_data"):
		return ""
	var data = ctrl.get_enemy_data()
	return str(data.type).strip_edges() if data != null else ""


## 首个目标（context.targets[0]），没有则 null
static func main_target(context: Dictionary):
	var targets = context.get("targets", [])
	if targets is Array and not targets.is_empty():
		return targets[0]
	return null


## 存活/全部敌人节点：优先 context.battle_controller，否则从 player_controller 向上找
static func enemy_nodes(context: Dictionary) -> Array:
	var bc = _battle(context)
	if bc == null:
		return []
	var out: Array = []
	for c in bc.get_enemy_controllers():
		if c != null:
			out.append(c)
	return out


## 当前天气/场地状态（战斗内优先 BattleEnvironment，否则 RunState）
static func environment_state(context: Dictionary):
	var bc = _battle(context)
	if bc != null:
		var be = bc.get("battle_environment")
		if be != null:
			var st = be.get("state")
			if st != null:
				return st
	var root = Engine.get_main_loop().get("root") as Node
	if root != null:
		var rm = root.get_node_or_null("RunManager")
		if rm != null and rm.get("run_state") != null:
			return rm.run_state.environment_state
	return null


static func environment_damage_multiplier(context: Dictionary, damage_type: String) -> float:
	var env = environment_state(context)
	if env != null and env.has_method("get_damage_multiplier"):
		return float(env.get_damage_multiplier(damage_type))
	return 1.0


static func environment_bonus(context: Dictionary, key: String) -> int:
	var env = environment_state(context)
	if env != null and env.has_method("get_bonus"):
		return int(env.get_bonus(key))
	return 0


## 取当前战斗的结构化记录器（没有则 null）
static func battle_log_of(context: Dictionary) -> BattleLog:
	var bc = _battle(context)
	if bc != null:
		var l = bc.get("battle_log")
		if l is BattleLog:
			return l
	return null


static func _battle(context: Dictionary):
	var bc = context.get("battle_controller")
	if bc != null:
		return bc
	var n = context.get("player_controller")
	if n == null:
		n = context.get("source_node")
	if not (n is Node):
		return null
	while n != null:
		if n.has_method("get_enemy_controllers"):
			return n
		n = n.get_parent()
	return null


## 节点或其父节点上的 LifeComponent
static func _life_of(node) -> LifeComponent:
	if not (node is Node):
		return null
	var n := node as Node
	var life := n.get_node_or_null("LifeComponent") as LifeComponent
	if life == null and n.get_parent() != null:
		life = n.get_parent().get_node_or_null("LifeComponent") as LifeComponent
	return life


## 节点或其父节点上的 BlockComponent
static func _block_of(node) -> BlockComponent:
	if not (node is Node):
		return null
	var n := node as Node
	var blk := n.get_node_or_null("BlockComponent") as BlockComponent
	if blk == null and n.get_parent() != null:
		blk = n.get_parent().get_node_or_null("BlockComponent") as BlockComponent
	return blk


## 节点或其父节点上的 StatusComponent
## 说明：这里刻意不写 StatusComponent 类型注解 —— StatusComponent 依赖 EffectStack，
## 而 EffectStack 依赖 BaseEffect；若此处引用类型会形成
## BaseEffect → BattleQuery → StatusComponent → EffectStack → BaseEffect 的全局类循环。
static func _status_of(node) -> Node:
	if not (node is Node):
		return null
	var n := node as Node
	var sc = n.get_node_or_null("StatusComponent")
	if sc == null and n.get_parent() != null:
		sc = n.get_parent().get_node_or_null("StatusComponent")
	return sc


# =========================================================
# 公开读取函数
# =========================================================

static func hp(node) -> int:
	var life := _life_of(node)
	return int(life.current_hp) if life != null else 0


static func max_hp_of(node) -> int:
	var life := _life_of(node)
	return int(life.max_hp) if life != null else 0


static func block(node) -> int:
	var blk := _block_of(node)
	return int(blk.current_block) if blk != null else 0


static func is_dead(node) -> bool:
	var life := _life_of(node)
	return bool(life.is_dead()) if life != null else true


static func stacks(node, status_id: String) -> int:
	var sc := _status_of(node)
	if sc != null and sc.has_method("get_status_stacks"):
		return int(sc.get_status_stacks(status_id))
	return 0


## 当前施法者所有「伴生」从其的当前生命值总和
static func symbiont_hp(context: Dictionary) -> int:
	var self_ctrl = context.get("enemy_controller")
	if self_ctrl == null:
		var source = context.get("source_node")
		if source is Node:
			self_ctrl = (source as Node).get_node_or_null("EnemyController")
	if self_ctrl == null:
		return 0
	var bc = context.get("battle_controller")
	if bc == null and self_ctrl.has_method("get_battle_controller"):
		bc = self_ctrl.get_battle_controller()
	if bc == null or not bc.has_method("get_enemy_controllers"):
		return 0
	var self_index: int = int(self_ctrl.get_enemy_index()) if self_ctrl.has_method("get_enemy_index") else -1
	var self_data = self_ctrl.get_enemy_data() if self_ctrl.has_method("get_enemy_data") else null
	var self_id: String = str(self_data.id) if self_data != null else ""
	var total := 0
	for ctrl in bc.get_enemy_controllers():
		if ctrl == null:
			continue
		var owner_node: Node = ctrl.get_parent()
		var trait_comp = owner_node.get_node_or_null("EnemyTraitComponent")
		if trait_comp == null or not trait_comp.has_trait("symbiosis"):
			continue
		var params: Dictionary = trait_comp.get_trait_params("symbiosis")
		var raw_leader = params.get("leader", -1)
		var leader_matches := false
		if raw_leader is int or raw_leader is float:
			leader_matches = int(raw_leader) == self_index
		elif raw_leader is String:
			leader_matches = not self_id.is_empty() and str(raw_leader) == self_id
		if not leader_matches:
			continue
		var life = owner_node.get_node_or_null("LifeComponent")
		if life == null or life.is_dead():
			continue
		total += int(life.current_hp)
	return total


## 当前目标（敌方）威势手牌数
static func target_might_count(context: Dictionary) -> int:
	var t = main_target(context)
	if t != null and t.has_method("get_planned_hand_size"):
		return int(t.get_planned_hand_size())
	return 0


static func hand_size(context: Dictionary) -> int:
	var hm = context.get("hand_manager")
	if hm == null:
		var pc = context.get("player_controller")
		if pc != null:
			hm = pc.get("hand_manager")
	if hm != null and hm.has_method("get_card_count"):
		return int(hm.get_card_count())
	return 0


static func pile_size(context: Dictionary, pile_field: String) -> int:
	var dm = context.get("deck_manager")
	if dm == null:
		var pc = context.get("player_controller")
		if pc != null:
			dm = pc.get("deck_manager")
	if dm == null:
		return 0
	var pile = dm.get(pile_field)
	return pile.size() if pile is Array else 0


static func deck_total(context: Dictionary) -> int:
	var cs = context.get("character_stats")
	if cs != null and cs.has_method("get_total_cards"):
		return int(cs.get_total_cards())
	return pile_size(context, "draw_pile") \
		+ pile_size(context, "discard_pile") \
		+ pile_size(context, "destroyed_pile")


static func gold(context: Dictionary) -> int:
	var cs = context.get("character_stats")
	if cs != null:
		var v = cs.get("gold")
		if v != null:
			return int(v)
	return 0


static func turn_number(context: Dictionary) -> int:
	var bc = _battle(context)
	if bc == null:
		return 0
	var tm = bc.get("turn_manager")
	if tm == null:
		return 0
	var v = tm.get("turn_number")
	return int(v) if v != null else 0


# =========================================================
# 内部辅助
# =========================================================

static func _lowest_hp(nodes: Array) -> int:
	if nodes.is_empty():
		return 0
	var lowest := hp(nodes[0])
	for i in range(1, nodes.size()):
		lowest = mini(lowest, hp(nodes[i]))
	return lowest


static func _highest_hp(nodes: Array) -> int:
	var highest := 0
	for n in nodes:
		highest = maxi(highest, hp(n))
	return highest
