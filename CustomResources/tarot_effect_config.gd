class_name TarotEffectConfig
extends Resource

# =========================================================
# 塔罗效果配置 (Demo 1.4)
# 职责：为"效果牌"（card_type=EFFECT）提供数据化配置
#   - effect_type 对应 TarotEffectExecutor 的一个基础原语名
#   - params 为该原语的参数
#   - adds_to_path 决定该效果牌是否显示在路径时间轴上（默认 true）
#
# 设计原则：先有可复用的基础原语（insert/remove/delay/skip/heal...），
#          再用本配置把原语组合成具体效果（战车/命运之轮/正义等）。
#
# 详见：开发文档/塔罗抽牌视图-设计方案.md §4.2 / §5
# =========================================================

# -------------------------
# 效果定义
# -------------------------
## 基础原语名，取值见 TarotEffectExecutor.PRIMITIVES
## 例： "insert_card" / "remove_cards" / "delay_cards" / "skip_cards"
##      / "heal" / "wheel_of_fortune" / "random_encounter"
##      / "gain_gold" / "lose_gold" / "add_flag"
@export var effect_type: String = ""

## 原语参数（键值对，含义随 effect_type 而定）
@export var params: Dictionary = {}

## 是否把这张效果牌显示在路径时间轴上（默认 true）
@export var adds_to_path: bool = true


# -------------------------
# UI 展示（可选）
# -------------------------
## 翻牌/结算时展示的描述（为空则用 TarotCard.description）
@export_multiline var description: String = ""


# =========================================================
# 公开接口
# =========================================================

## 是否已正确配置（effect_type 非空）
func is_valid() -> bool:
	return not effect_type.is_empty()


## 取一个参数（带默认值）
func get_param(key: String, default_value: Variant = null) -> Variant:
	return params.get(key, default_value)


## 简短描述（日志用）
func get_short_label() -> String:
	return "%s(%s)" % [effect_type, str(params)]
