class_name TarotDrawState
extends Node

# =========================================================
# 塔罗抽牌状态基类 (Demo 1.4)
# 职责：为 TarotDrawStateMachine 提供统一状态接口
# 详见：开发文档/塔罗抽牌视图-设计方案.md §6
# =========================================================

signal transition_requested(state_name: StringName, msg: Dictionary)

## 由状态机注入的控制器引用（不标注类型以避免循环依赖）
var controller = null


func enter(_msg: Dictionary = {}) -> void:
	pass


func exit() -> void:
	pass


## 玩家点击"抽牌 / 确认"按钮
func on_confirm_pressed() -> void:
	pass


## 玩家点击某张候选牌
func on_candidate_clicked(_card_id: String) -> void:
	pass
