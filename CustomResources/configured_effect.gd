class_name ConfiguredEffect
extends Resource

# =========================================================
# 效果配置 Resource (Demo 0.6)
# 职责：描述技能中的一个效果项 — 拖入效果脚本 + 配置参数字典
# 用法：在 Skill.tres 的 effects 数组中创建，填写 effect_script 和 params
# =========================================================

# -------------------------
# @export 变量
# -------------------------
@export_group("Effect Configuration")
## 指向继承 BaseEffect 的效果脚本路径（如 "res://Core/Effects/damage_effect.gd"）
## 使用路径字符串避免 Script 类型带来的编译期 BattleAPI 依赖
@export var effect_script_path: String = ""
## 效果参数，如 {"amount": 5, "damage_type": "physical"}
@export var params: Dictionary = {}


# =========================================================
# 公开接口
# =========================================================

func get_param(key: String, default = null):
	return params.get(key, default)
