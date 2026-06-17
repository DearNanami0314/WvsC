class_name Status
extends RefCounted

# =========================================================
# 状态运行时实例 (Demo 0.7)
# 职责：持有 StatusData 引用 + 运行时状态（层数、剩余回合）
# 由 StatusData.create_instance() 创建
# =========================================================

## 指回静态配置模板
var data: StatusData
## 当前层数
var current_stacks: int = 1
## 剩余持续回合（0 = 永久，不移除，忽略 default_duration=0 的情况）
var remaining_duration: int = 0
