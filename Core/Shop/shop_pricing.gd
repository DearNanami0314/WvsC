class_name ShopPricing
extends RefCounted

# =========================================================
# 商店定价规则 (Demo 1.7)
# 职责：按卡牌稀有度给出基础价与随机价格
#   Common    5 ± 1  → 4~6
#   Uncommon  8 ± 2  → 6~10
#   Rare     12 ± 3  → 9~15
#   Legendary 20 ± 4 → 16~24
# 商店运行时（P3）从这里取价，卡牌本身只记录 rarity。
# =========================================================

const BASE_PRICES := {
	CardData.Rarity.COMMON: 5,
	CardData.Rarity.UNCOMMON: 8,
	CardData.Rarity.RARE: 12,
	CardData.Rarity.LEGENDARY: 20,
}

const PRICE_SPREADS := {
	CardData.Rarity.COMMON: 1,
	CardData.Rarity.UNCOMMON: 2,
	CardData.Rarity.RARE: 3,
	CardData.Rarity.LEGENDARY: 4,
}


## 基础价（不随机）
static func base_price(rarity: int) -> int:
	return int(BASE_PRICES.get(rarity, BASE_PRICES[CardData.Rarity.COMMON]))


## 随机价格；rng 为空时使用全局随机
static func roll_price(rarity: int, rng: RandomNumberGenerator = null) -> int:
	var base := base_price(rarity)
	var spread := int(PRICE_SPREADS.get(rarity, 1))
	var offset := 0
	if rng != null:
		offset = rng.randi_range(-spread, spread)
	else:
		offset = RunManager.rand_range_int(-spread, spread)
	return maxi(1, base + offset)


## 价格区间（用于 UI 提示/测试）
static func price_range(rarity: int) -> Vector2i:
	var base := base_price(rarity)
	var spread := int(PRICE_SPREADS.get(rarity, 1))
	return Vector2i(maxi(1, base - spread), base + spread)
