class_name EnemyTraitHandler
extends RefCounted

# =========================================================
# 怪物词条 handler 基类 (Demo 1.8-P1)
# 职责：词条的具体行为实现；由 EnemyTraitComponent 按 data.handler 实例化
# 约定：所有回调默认为空；子类只覆写需要的事件
# =========================================================

## 所属词条组件（Node）
var component = null
## 词条定义（EnemyTraitData）
var data: EnemyTraitData = null
## 本敌人的实例参数（enemies.csv traits JSON 中除 id 外的键）
var params: Dictionary = {}


# =========================================================
# 生命周期
# =========================================================

func setup(p_component, p_data: EnemyTraitData, p_params: Dictionary) -> void:
	component = p_component
	data = p_data
	params = p_params.duplicate(true)


# =========================================================
# 公共接口
# =========================================================

## UI 标签（默认使用词条名；参数化词条覆盖）
func get_label() -> String:
	return data.trait_name if data != null else ""


## 战斗开始（词条状态施加等）
func on_battle_start() -> void:
	pass


## 回合开始（side = Phase.Side）
func on_turn_start(_side: int) -> void:
	pass


## 回合结束（side = Phase.Side）
func on_turn_end(_side: int) -> void:
	pass


## 自己造成伤害后
func on_damage_dealt(_target_name: String, _amount: int, _final_amount: int, _damage_type: String) -> void:
	pass


## 自己受到伤害后
func on_damage_taken(_source: String, _amount: int, _final_amount: int, _damage_type: String) -> void:
	pass


## HP 已经扣除伤害、尚未进行死亡判定时调用（莫比乌斯等）
func after_damage_taken(_amount: int) -> void:
	pass


## 伤害结算到护甲之前（同步）
func before_damage(_target: Node, _amount: int, _damage_type: String) -> void:
	pass


func modify_incoming_damage(amount: int, _damage_type: String) -> int:
	return amount


## 被动伤害交互（弱点 / 抗力 / 免疫），由词条自身提供而非状态
func get_damage_interaction(_damage_type: String) -> Dictionary:
	return {}


func modify_outgoing_damage(amount: int, _damage_type: String) -> int:
	return amount


## 致命伤害拦截；返回 true 表示已阻止死亡
func try_prevent_death(_source: String) -> bool:
	return false


## 即使 HP 为 0 也视为未死亡（伴生等）
func is_death_protected() -> bool:
	return false


## 任意敌人死亡事件（用于伴生等需要监听领导者的词条）
func on_enemy_died(_index: int) -> void:
	pass


## 战斗开始前是否需要一次额外行动（突袭）
func wants_pre_battle_action() -> bool:
	return false


# =========================================================
# 依赖访问
# =========================================================

func get_owner_node() -> Node:
	return component.get_owner_node() if component != null else null


func get_life() -> Node:
	var owner := get_owner_node()
	return owner.get_node_or_null("LifeComponent") if owner != null else null


func get_status_component() -> Node:
	var owner := get_owner_node()
	return owner.get_node_or_null("StatusComponent") if owner != null else null


func get_player_controller() -> Node:
	return component.get_player_controller() if component != null else null


func get_deck_manager() -> Node:
	return component.get_deck_manager() if component != null else null


func get_effect_stack():
	return component.get_effect_stack() if component != null else null
