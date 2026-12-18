class_name DamageTypes
extends RefCounted

# =========================================================
# 伤害类型定义 (Demo 1.7.4)
# 职责：统一伤害类型 id、物理类型判断、旧数据兼容
# =========================================================

const SLASH := "slash"
const PIERCE := "pierce"
const BLUNT := "blunt"
const BURN := "burn"
const FREEZE := "freeze"
const POISON := "poison"
const FORCE := "force"
const PSYCHIC := "psychic"
const RADIANT := "radiant"
const NECROTIC := "necrotic"

const ALL: Array[String] = [
	SLASH, PIERCE, BLUNT,
	BURN, FREEZE, POISON, FORCE, PSYCHIC, RADIANT, NECROTIC,
]

## 前三种属于物理伤害
const PHYSICAL: Array[String] = [SLASH, PIERCE, BLUNT]

const DISPLAY_NAMES: Dictionary = {
	SLASH: "挥砍",
	PIERCE: "穿刺",
	BLUNT: "钝击",
	BURN: "灼烧",
	FREEZE: "冷冻",
	POISON: "毒素",
	FORCE: "力场",
	PSYCHIC: "心灵",
	RADIANT: "光耀",
	NECROTIC: "暗蚀",
}


## 伤害组标记：绑定时表示「全部物理类型」
const GROUP_PHYSICAL := "physical"


## 空值 / 旧版 physical 统一视为挥砍
static func normalize(value: String) -> String:
	var id := value.strip_edges().to_lower()
	if id.is_empty() or id == "physical":
		return SLASH
	return id


static func is_valid(value: String) -> bool:
	return ALL.has(normalize(value))


static func is_physical(value: String) -> bool:
	return PHYSICAL.has(normalize(value))


static func display_name(value: String) -> String:
	var raw := value.strip_edges().to_lower()
	if raw == GROUP_PHYSICAL:
		return "物理"
	return str(DISPLAY_NAMES.get(normalize(value), value))


static func list_text() -> String:
	return " / ".join(ALL.duplicate())
