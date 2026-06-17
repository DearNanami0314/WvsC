class_name LifeComponent
extends Node

# =========================================================
# 生命组件基类 (Demo 0.8)
# 职责：封装生命管理逻辑，子类重写 take_damage() / heal()
# 约定：死亡时 emit died 信号 → 由子类转发到 Events
# =========================================================

# -------------------------
# 信号
# -------------------------
## 组件死亡（由子类 emit）
signal died(source: String)
## HP 变化（Enemy 子类使用）
signal hp_changed(current: int, max_hp: int)

# -------------------------
# @export 变量
# -------------------------
@export var max_hp: int = 10

# -------------------------
# 运行时变量
# -------------------------
var current_hp: int = 0 : set = _set_current_hp


# =========================================================
# 公开接口 — 子类必须重写
# =========================================================

func take_damage(_amount: int, _source: String) -> void:
	push_warning("[LifeComponent] take_damage() must be overridden by subclass")


func heal(_amount: int) -> int:
	return 0


func is_dead() -> bool:
	return false


# =========================================================
# 内部实现
# =========================================================

func _set_current_hp(value: int) -> void:
	current_hp = clampi(value, 0, max_hp)
	hp_changed.emit(current_hp, max_hp)


func _emit_death(source: String) -> void:
	died.emit(source)
