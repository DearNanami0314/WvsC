class_name Status
extends RefCounted

# =========================================================
# 状态运行时实例 (Demo 0.7)
# 职责：持有 StatusData 引用 + 运行时状态（层数 + 释放者侧别 + 衰减延迟）
# 由 StatusData.create_instance() 创建
# =========================================================

## 指回静态配置模板（StatusData）
## ⚠ 刻意不写 `: StatusData` 类型标注：StatusData.create_instance() 已引用 Status，
##   若这里再标注会形成 Status ↔ StatusData 循环脚本引用 → 两个脚本（连带
##   StatusTrigger / ConfiguredEffect）退出时泄漏（"4 resources still in use"），
##   并导致 headless 退出析构期按地址顺序随机崩溃（access violation）。
var data
## 当前层数
var current_stacks: int = 1
## 释放者侧别（用于"持续到释放者回合开始 -1 层"的衰减机制）
## -1 = 未设置（兼容旧调用，按携带者自己的回合衰减）
var caster_side: int = -1
## 衰减延迟：下次释放者回合开始时先减 delay，delay>0 时跳过衰减
## 用于"战斗开始时施加的 buff"等场景，让该状态跳过首次衰减
var decay_delay: int = 0
## 来源标识：用于标记该状态由谁施加（如 "hold:clubs_j" 表示来自 ♣J 持有效果）
## 同 id 但不同 source_id 的状态会各自独立存在，便于按来源整体移除
var source_id: String = ""
## 独立持续时间：-1 = 永久（常驻/持有效果），>0 = 携带者回合开始时 -1
## 与 current_stacks 分离，层数表示数值（如弱点5），持续时间单独倒计时
var remaining_turns: int = -1
## 本次施加绑定的伤害类型；空 = 使用 StatusData.damage_type_id 默认值
## 弱点 / 抗力 / 免疫 通过它区分“灼烧弱点”和“挥砍弱点”等实例
var damage_type_id: String = ""

## 运行时关联/维持信息
var owner_component: Node = null
var maintainer_node: Node = null
var link_peer = null