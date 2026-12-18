class_name EnemyTraitData
extends Resource

# =========================================================
# 怪物词条定义 (Demo 1.8-P1)
# 职责：静态配置词条的 id / 名称 / 描述 / handler
#   - 具体数值与伤害类型由 enemies.csv 的 traits JSON 实例参数提供
#   - 例如同一「弱点」词条可实例化为「弱点 5 灼烧」或「弱点 3 毒素」
# =========================================================

@export_group("Basic")
@export var id: String = ""
@export var trait_name: String = ""
@export_multiline var description: String = ""

@export_group("Display")
## 预留图标路径（P1 暂不使用；词条以文字标签显示）
@export var icon_path: String = ""
## 品质：决定 UI 标签颜色
@export_enum("Common", "Rare", "Negative") var rarity: int = 0

@export_group("Behavior")
## handler 注册名：ambush / tough / undying / corrode / corrupt / whisper / damage_interaction
@export var handler: String = ""
## 该词条对怪物牌堆的修饰：空 = 标准牌堆；even = 纯偶数牌堆
@export var deck_mode: String = ""


static func rarity_name(value: int) -> String:
	match value:
		1: return "稀有"
		2: return "负面"
		_: return "普通"


static func rarity_color(value: int) -> Color:
	match value:
		1: return Color("#e8c56a")
		2: return Color("#e06a6a")
		_: return Color("#6fa8ff")
