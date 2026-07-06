class_name ShopData
extends Resource

# =========================================================
# 商店数据 (Demo 1.0)
# 职责：定义一个商店节点的完整配置——商品、定价、删卡服务
#   - 数据驱动：不同商店只需创建不同 .tres
#   - 由 ShopNode.shop_data 引用
# =========================================================

# -------------------------
# 商品卡牌
# -------------------------
## 可购买的卡牌池
@export var card_pool: Array[CardData] = []
## 对应价格（与 card_pool 等长，一一对应）
@export var card_prices: Array[int] = []
## 打折卡索引（-1 = 随机选一张打折，>=0 = 指定索引）
@export var card_sale_index: int = -1
## 打折力度（0.5 = 半价）
@export var card_sale_ratio: float = 0.5

# -------------------------
# 删卡服务
# -------------------------
## 删卡基础价格
@export var delete_cost: int = 5
## 最多删卡次数
@export var max_deletes: int = 2
## 每次删卡后涨价（STS 式递增）
@export var delete_cost_growth: int = 25

# -------------------------
# 遗物（未来扩展）
# -------------------------
## 遗物池（预留，Demo 1.0 暂不实现遗物商店）
@export var relic_pool: Array = []
## 遗物对应价格
@export var relic_prices: Array[int] = []


# =========================================================
# 运行时辅助方法
# =========================================================

## 获取指定卡牌的当前价格
func get_card_price(index: int) -> int:
	if index < 0 or index >= card_prices.size():
		return 0
	var price := card_prices[index]
	# 打折
	if card_sale_index >= 0 and index == card_sale_index:
		price = int(price * card_sale_ratio)
	return price

## 获取删卡服务的当前价格（根据已删次数）
func get_delete_cost(deletes_used: int) -> int:
	return delete_cost + delete_cost_growth * deletes_used

## 是否还能删卡
func can_delete(deletes_used: int) -> bool:
	return deletes_used < max_deletes

## 卡牌数量
func get_card_count() -> int:
	return card_pool.size()
