class_name BlockComponent
extends Node

# =========================================================
# 护甲组件 (Demo 0.8)
# 职责：管理护甲值，吸收伤害
# 约定：战役开始时初始化，回合开始时可选择清空
# =========================================================

# -------------------------
# 信号
# -------------------------
signal block_changed(current: int)

# -------------------------
# 运行时变量
# -------------------------
var current_block: int = 0 : set = _set_current_block


# =========================================================
# 公开接口
# =========================================================

func add_block(amount: int) -> void:
	if amount <= 0:
		return
	current_block += amount


func strip_block(amount: int) -> int:
	if amount <= 0:
		return 0
	var stripped := mini(amount, current_block)
	current_block -= stripped
	return stripped


## 吸收伤害，返回剩余伤害
func absorb_damage(damage: int) -> int:
	if damage <= 0 or current_block <= 0:
		return damage
	var absorbed := mini(damage, current_block)
	current_block -= absorbed
	Log.d("[BlockComponent] 护甲吸收: absorbed=%d, remaining_block=%d" % [absorbed, current_block])
	return damage - absorbed


func clear_block() -> void:
	current_block = 0


func has_block() -> bool:
	return current_block > 0


# =========================================================
# 内部实现
# =========================================================

func _set_current_block(value: int) -> void:
	current_block = maxi(value, 0)
	block_changed.emit(current_block)
