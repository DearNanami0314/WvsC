class_name BloodlustCharm
extends "res://Core/relic_base.gd"

# =========================================================
# 嗜血护符 — 被动遗物演示 (Demo 0.6)
# 效果：每次造成 >= 3 点伤害时，额外抽 1 张牌
# 演示：监听 Events.damage_dealt → 创建 DrawEffect → 压入 EffectStack
# =========================================================

const DRAW_EFFECT_SCRIPT := preload("res://Core/Effects/draw_effect.gd")
const TRIGGER_THRESHOLD := 3


func _on_setup() -> void:
	Events.damage_dealt.connect(_on_damage_dealt)
	Log.d("[BloodlustCharm] 遗物已激活：伤害 >= %d 时额外抽 1 张牌" % TRIGGER_THRESHOLD)


func _on_damage_dealt(_source: String, _target: String, _amount: int, final_amount: int, damage_type: String) -> void:
	# 嗜血护符只响应"攻击伤害"，DoT（中毒/燃烧/流血）不应触发抽牌
	if damage_type != "physical":
		return
	if final_amount < TRIGGER_THRESHOLD:
		return
	if effect_stack == null:
		return

	var effect: BaseEffect = DRAW_EFFECT_SCRIPT.new()
	effect.setup({"amount": 1})
	effect_stack.push(effect, {"source": "bloodlust_charm"})

	Log.d("[BloodlustCharm] 触发遗物：伤害 %d >= %d，压入额外抽牌效果" % [final_amount, TRIGGER_THRESHOLD])
	if Events:
		Events.append_battle_log("嗜血护符触发：额外抽 1 张牌", "HAND")
