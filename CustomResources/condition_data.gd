class_name ConditionData
extends Resource

# =========================================================
# 条件数据 (Demo 1.0)
# 职责：描述一个基于 CharacterStats 的条件判断
#   - 用于 ExploreOption.condition（选项是否可选/可见）
#   - is_met() 返回 true/false
# =========================================================

# -------------------------
# 比较方式
# -------------------------
enum Comparison {
	HAS_FLAG,       ## 角色拥有指定标记
	NOT_HAS_FLAG,   ## 角色不拥有指定标记
	GOLD_GTE,       ## 金币 >= expected_value
	GOLD_LTE,       ## 金币 <= expected_value
	HP_GTE,         ## 当前生命 >= expected_value
	HP_LTE,         ## 当前生命 <= expected_value
	MODIFIER_GTE,   ## 修正器[key] >= expected_value
	MODIFIER_LTE,   ## 修正器[key] <= expected_value
	FLAG_GTE,       ## flag 数值 >= expected_value
	FLAG_LTE,       ## flag 数值 <= expected_value
	FLAG_EQ,        ## flag 数值 == expected_value
	FLAG_NEQ,       ## flag 数值 != expected_value
}

# -------------------------
# @export 变量
# -------------------------
## 比较目标名（flag名 / modifier key）
@export var target: String = ""
## 比较方式
@export var comparison: Comparison = Comparison.HAS_FLAG
## 比较值（用于 >= / <= 等数值比较）
@export var expected_value: int = 0


# =========================================================
# 公开接口
# =========================================================

## 检查条件是否满足
func is_met(stats: CharacterStats) -> bool:
	if stats == null:
		return false

	match comparison:
		Comparison.HAS_FLAG:
			return stats.has_flag(target)
		Comparison.NOT_HAS_FLAG:
			return not stats.has_flag(target)
		Comparison.GOLD_GTE:
			return stats.gold >= expected_value
		Comparison.GOLD_LTE:
			return stats.gold <= expected_value
		Comparison.HP_GTE:
			return stats.current_hp >= expected_value
		Comparison.HP_LTE:
			return stats.current_hp <= expected_value
		Comparison.MODIFIER_GTE:
			return stats.get_modifier(target) >= float(expected_value)
		Comparison.MODIFIER_LTE:
			return stats.get_modifier(target) <= float(expected_value)
		Comparison.FLAG_GTE:
			return stats.get_flag(target) >= expected_value
		Comparison.FLAG_LTE:
			return stats.get_flag(target) <= expected_value
		Comparison.FLAG_EQ:
			return stats.get_flag(target) == expected_value
		Comparison.FLAG_NEQ:
			return stats.get_flag(target) != expected_value
		_:
			push_warning("[ConditionData] 未知比较方式: %d" % comparison)
			return false
