class_name EnemyTraitComponent
extends Node

# =========================================================
# 怪物词条组件 (Demo 1.8-P1)
# 职责：
#   - 解析 EnemyData.traits（String / Dictionary 实例）
#   - 按 data.handler 实例化 handler
#   - 订阅全局事件并派发给 handler
#   - 提供死亡拦截、突袭判定、UI 标签等接口
# 挂载：Enemy 根节点下（与 EnemyController / EnemyUI 同级）
# =========================================================

signal traits_changed

const TRAIT_REGISTRY := preload("res://Generated/enemy_trait_registry.gd")
const HANDLERS: Dictionary = {
	"ambush": preload("res://Core/Traits/handlers/ambush_trait.gd"),
	"tough": preload("res://Core/Traits/handlers/tough_trait.gd"),
	"undying": preload("res://Core/Traits/handlers/undying_trait.gd"),
	"corrode": preload("res://Core/Traits/handlers/corrode_trait.gd"),
	"corrupt": preload("res://Core/Traits/handlers/corrupt_trait.gd"),
	"whisper": preload("res://Core/Traits/handlers/whisper_trait.gd"),
	"damage_interaction": preload("res://Core/Traits/handlers/damage_interaction_trait.gd"),
	"time_axis": preload("res://Core/Traits/handlers/time_axis_trait.gd"),
	"deck_even": preload("res://Core/Traits/handlers/deck_even_trait.gd"),
	"silk_gland": preload("res://Core/Traits/handlers/silk_gland_trait.gd"),
	"thick_skin": preload("res://Core/Traits/handlers/thick_skin_trait.gd"),
	"nimble": preload("res://Core/Traits/handlers/nimble_trait.gd"),
	"tear": preload("res://Core/Traits/handlers/tear_trait.gd"),
	"link": preload("res://Core/Traits/handlers/link_trait.gd"),
	"symbiosis": preload("res://Core/Traits/handlers/symbiosis_trait.gd"),
	"mobius": preload("res://Core/Traits/handlers/mobius_trait.gd"),
}

## [{data: EnemyTraitData, params: Dictionary, handler: EnemyTraitHandler}]
var assignments: Array = []

var _data: EnemyData = null
var _controller = null
var _player_controller: Node = null
var _effect_stack = null
var _enemy_index: int = -1
var _dead := false
var _current_side: int = Phase.Side.PLAYER


# =========================================================
# 生命周期
# =========================================================

func setup(data: EnemyData, controller, player_controller: Node, enemy_index: int) -> void:
	_data = data
	_controller = controller
	_player_controller = player_controller
	_enemy_index = enemy_index
	if _player_controller != null and _player_controller.has_method("get_effect_stack"):
		_effect_stack = _player_controller.get_effect_stack()

	_resolve_assignments()
	_connect_events()
	traits_changed.emit()

	Log.d("[EnemyTraitComponent] %s 词条=%d" % [_owner_name(), assignments.size()])


func _resolve_assignments() -> void:
	assignments.clear()
	if _data == null:
		return

	for spec in _data.traits:
		var trait_id := ""
		var params: Dictionary = {}
		if spec is String:
			trait_id = str(spec)
		elif spec is Dictionary:
			trait_id = str(spec.get("id", ""))
			params = (spec as Dictionary).duplicate(true)
			params.erase("id")
		if trait_id.is_empty():
			continue

		var trait_data = TRAIT_REGISTRY.get_entry(trait_id)
		if not (trait_data is EnemyTraitData):
			push_warning("[EnemyTraitComponent] 未知词条: %s" % trait_id)
			continue

		var handler_script: Script = HANDLERS.get(trait_data.handler)
		if handler_script == null:
			push_warning("[EnemyTraitComponent] 未知词条 handler: %s (%s)" % [trait_data.handler, trait_id])
			continue

		var handler = handler_script.new()
		handler.setup(self, trait_data, params)
		assignments.append({
			"data": trait_data,
			"params": params,
			"handler": handler,
		})


func _connect_events() -> void:
	if not Events.turn_started.is_connected(_on_turn_started):
		Events.turn_started.connect(_on_turn_started)
	if not Events.turn_ended.is_connected(_on_turn_ended):
		Events.turn_ended.connect(_on_turn_ended)
	if not Events.damage_dealt.is_connected(_on_damage_dealt):
		Events.damage_dealt.connect(_on_damage_dealt)
	if not Events.damage_incoming.is_connected(_on_damage_incoming):
		Events.damage_incoming.connect(_on_damage_incoming)
	if not Events.enemy_died.is_connected(_on_enemy_died):
		Events.enemy_died.connect(_on_enemy_died)


# =========================================================
# 公共接口
# =========================================================

## 从敌人的 traits 配置中解析牌堆模式（供 BattleController 建牌堆前调用）
static func get_deck_mode_for(data: EnemyData) -> String:
	if data == null:
		return ""
	for spec in data.traits:
		var trait_id := ""
		if spec is String:
			trait_id = str(spec)
		elif spec is Dictionary:
			trait_id = str((spec as Dictionary).get("id", ""))
		if trait_id.is_empty():
			continue
		var trait_data = TRAIT_REGISTRY.get_entry(trait_id)
		if trait_data is EnemyTraitData and not str(trait_data.deck_mode).is_empty():
			return str(trait_data.deck_mode)
	return ""


func get_owner_node() -> Node:
	return get_parent()


func get_enemy_data() -> EnemyData:
	return _data


## 时间轴配置（混沌因子）；没有该词条返回空字典
func get_time_axis_config() -> Dictionary:
	for a in assignments:
		var h = a.get("handler")
		if h != null and h.has_method("get_axis_config"):
			return h.get_axis_config()
	return {}


func get_enemy_index() -> int:
	return _enemy_index


func get_battle_controller():
	if _controller != null and _controller.has_method("get_battle_controller"):
		return _controller.get_battle_controller()
	return null


func get_player_controller() -> Node:
	return _player_controller


func get_deck_manager() -> Node:
	if _player_controller == null:
		return null
	return _player_controller.get("deck_manager")


func get_effect_stack():
	return _effect_stack


func get_current_side() -> int:
	return _current_side


func has_trait(trait_id: String) -> bool:
	for a in assignments:
		var d: EnemyTraitData = a.get("data")
		if d != null and d.id == trait_id:
			return true
	return false


func get_trait_params(trait_id: String) -> Dictionary:
	for a in assignments:
		var d: EnemyTraitData = a.get("data")
		if d != null and d.id == trait_id:
			return a.get("params", {})
	return {}


## 是否有词条让该敌人 HP 为 0 也不死亡
func is_death_protected() -> bool:
	for a in assignments:
		var h = a.get("handler")
		if h != null and h.has_method("is_death_protected") and h.is_death_protected():
			return true
	return false


## 给敌方施加束缚时额外增加的层数（丝腺等词条汇总）。
func get_bound_bonus() -> int:
	var total := 0
	for a in assignments:
		var h = a.get("handler")
		if h != null and h.has_method("get_bound_bonus"):
			total += maxi(int(h.get_bound_bonus()), 0)
	return total


## 被动伤害交互：汇总词条提供的弱点 / 抗力 / 免疫（同类取最高）
func get_damage_interaction(damage_type: String) -> Dictionary:
	var weakness := 0
	var resistance := 0
	var immunity := false
	var type_id := DamageTypes.normalize(damage_type)
	for a in assignments:
		var h = a.get("handler")
		if h == null or not h.has_method("get_damage_interaction"):
			continue
		var interaction: Dictionary = h.get_damage_interaction(type_id)
		if interaction.is_empty():
			continue
		weakness = maxi(weakness, int(interaction.get("weakness", 0)))
		resistance = maxi(resistance, int(interaction.get("resistance", 0)))
		immunity = immunity or bool(interaction.get("immunity", false))
	return {"weakness": weakness, "resistance": resistance, "immunity": immunity}


## 应用词条被动伤害交互：免疫归零，否则 +弱点 -抗力
func modify_damage_interaction(amount: int, damage_type: String) -> int:
	var interaction := get_damage_interaction(damage_type)
	if bool(interaction.get("immunity", false)):
		return 0
	return maxi(amount + int(interaction.get("weakness", 0)) - int(interaction.get("resistance", 0)), 0)


## 依次应用所有词条的受伤修正，返回最终伤害
func modify_incoming_damage(amount: int, damage_type: String) -> int:
	var result := maxi(amount, 0)
	for a in assignments:
		var h = a.get("handler")
		if h != null and h.has_method("modify_incoming_damage"):
			result = maxi(int(h.modify_incoming_damage(result, damage_type)), 0)
	return result


## 依次应用所有词条的增伤修正，返回最终伤害
func modify_outgoing_damage(amount: int, damage_type: String) -> int:
	var result := maxi(amount, 0)
	for a in assignments:
		var h = a.get("handler")
		if h != null and h.has_method("modify_outgoing_damage"):
			result = maxi(int(h.modify_outgoing_damage(result, damage_type)), 0)
	return result


## 是否需要战斗开始前的额外行动（突袭）
func wants_ambush() -> bool:
	for a in assignments:
		var h = a.get("handler")
		if h != null and h.wants_pre_battle_action():
			return true
	return false


## UI 标签（参数化词条由 handler 组合，如「弱点 5 · 灼烧」）
func get_labels() -> Array:
	var out: Array = []
	for e in get_label_entries():
		out.append(e["label"])
	return out


## UI 标签 + 品质（供词条栏按品质着色）
func get_label_entries() -> Array:
	var out: Array = []
	for a in assignments:
		var d: EnemyTraitData = a.get("data")
		var h = a.get("handler")
		var text := str(d.trait_name) if d != null else ""
		if h != null:
			text = h.get_label()
		out.append({
			"label": text,
			"rarity": int(d.rarity) if d != null else 0,
		})
	return out


func get_tooltip() -> String:
	var parts: Array = []
	for a in assignments:
		var d: EnemyTraitData = a.get("data")
		if d != null:
			parts.append("%s：%s" % [d.trait_name, d.description])
	return "\n".join(parts)


# =========================================================
# 事件派发
# =========================================================

func on_battle_start() -> void:
	for a in assignments:
		var h = a.get("handler")
		if h != null:
			h.on_battle_start()


func try_prevent_death(source: String) -> bool:
	for a in assignments:
		var h = a.get("handler")
		if h != null and h.try_prevent_death(source):
			return true
	return false


func _on_turn_started(side: int) -> void:
	_current_side = side
	for a in assignments:
		var h = a.get("handler")
		if h != null:
			h.on_turn_start(side)


func _on_turn_ended(side: int) -> void:
	for a in assignments:
		var h = a.get("handler")
		if h != null:
			h.on_turn_end(side)


func after_damage_taken(amount: int) -> void:
	for a in assignments:
		var h = a.get("handler")
		if h != null:
			h.after_damage_taken(amount)


func _on_damage_dealt(source: String, target: String, amount: int, final_amount: int, damage_type: String) -> void:
	if final_amount <= 0:
		return
	if source == _source_label():
		for a in assignments:
			var h = a.get("handler")
			if h != null:
				h.on_damage_dealt(target, amount, final_amount, damage_type)
	if target == _owner_name():
		for a in assignments:
			var h = a.get("handler")
			if h != null:
				h.on_damage_taken(source, amount, final_amount, damage_type)


## 护甲吸收前的同步窗口（腐蚀）
func _on_damage_incoming(source: String, target_node: Node, amount: int, damage_type: String) -> void:
	if source != _source_label():
		return
	for a in assignments:
		var h = a.get("handler")
		if h != null:
			h.before_damage(target_node, amount, damage_type)


func _on_enemy_died(index: int) -> void:
	if index == _enemy_index:
		_dead = true
	for a in assignments:
		var h = a.get("handler")
		if h != null:
			h.on_enemy_died(index)


# =========================================================
# 内部
# =========================================================

func _owner_name() -> String:
	var owner := get_owner_node()
	return owner.name if owner != null else "?"


func _source_label() -> String:
	return "enemy_%d" % _enemy_index
