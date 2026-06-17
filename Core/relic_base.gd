class_name RelicBase
extends Node

# =========================================================
# 遗物基类 (Demo 0.6)
# 职责：被动遗物可通过 setup() 获得 EffectStack 引用，
#       在信号回调中动态创建效果压入 EffectStack 实现连锁
# =========================================================

var effect_stack: EffectStack


func setup(stack: EffectStack) -> void:
	effect_stack = stack
	_on_setup()


## 子类覆写：连接信号、初始化状态
func _on_setup() -> void:
	pass
