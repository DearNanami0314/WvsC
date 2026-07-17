class_name Status
extends RefCounted

# =========================================================
# 状态运行时实例 (Demo 0.7)
# 职责：持有 StatusData 引用 + 运行时状态（层数 + 释放者侧别 + 衰减延迟）
# 由 StatusData.create_instance() 创建
# =========================================================

## 指回静态配置模板
var data: StatusData
## 当前层数
var current_stacks: int = 1
## 释放者侧别（用于"持续到释放者回合开始 -1 层"的衰减机制）
## -1 = 未设置（兼容旧调用，按携带者自己的回合衰减）
var caster_side: int = -1
## 衰减延迟：下次释放者回合开始时先减 delay，delay>0 时跳过衰减
## 用于"战斗开始时施加的 buff"等场景，让该状态跳过首次衰减
var decay_delay: int = 0