class_name ShopData
extends Resource

# =========================================================
# 商店配置 (Demo 1.0 → Demo 1.7)
# 职责：定义一个商店节点的随机货架规则
#   - 数据驱动：Design/Tables/shops/shops.csv → Data/Shops/*.tres
#   - 由 ShopNode.shop_data 引用
#   - 运行时由 ShopRuntime 生成具体商品/价格/售罄状态
# =========================================================

@export_group("Identity")
@export var id: String = ""
@export var display_name: String = "商店"

@export_group("Offers")
## 卡牌商品数量
@export var card_offer_count: int = 3
## 技能商品数量
@export var skill_offer_count: int = 1
## 是否允许普通牌 A~10 进入卡池（默认关闭：商店主要卖特殊牌）
@export var include_normal_cards: bool = false
## 卡牌稀有度权重，格式 "Common:50|Uncommon:35|Rare:13|Legendary:2"
@export var card_rarity_weights: String = "Common:50|Uncommon:35|Rare:13|Legendary:2"
## 技能稀有度权重，格式 "Common:60|Uncommon:30|Rare:10"
@export var skill_rarity_weights: String = "Common:60|Uncommon:30|Rare:10"

@export_group("Sale")
## 每件商品单独打折的概率（0 = 不打折）
@export_range(0.0, 1.0, 0.01) var sale_chance: float = 0.2
## 打折力度（0.5 = 半价）
@export_range(0.1, 1.0, 0.05) var sale_ratio: float = 0.5

@export_group("Reroll")
@export var reroll_cost: int = 3
@export var reroll_growth: int = 2
@export var max_rerolls: int = 3

@export_group("Remove")
@export var remove_enabled: bool = true
@export var remove_cost: int = 5
@export var remove_growth: int = 5
@export var max_removes: int = 2


# =========================================================
# 运行时辅助
# =========================================================

func get_reroll_cost(rerolls_used: int) -> int:
	return reroll_cost + reroll_growth * rerolls_used


func can_reroll(rerolls_used: int) -> bool:
	return max_rerolls < 0 or rerolls_used < max_rerolls


func get_remove_cost(removes_used: int) -> int:
	return remove_cost + remove_growth * removes_used


func can_remove(removes_used: int) -> bool:
	if not remove_enabled:
		return false
	return max_removes < 0 or removes_used < max_removes
