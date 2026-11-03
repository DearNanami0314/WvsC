# Demo 1.7 P3 — 商店系统

> 状态：**P3 完成**
> 验证：`import all --dry` 全表 0 差异；28/28 测试通过
> 上游：`Demo1.7-P1-卡牌数据地基.md`、`Demo1.7-P2-技能槽位与草案技能.md`

---

## 1. 商店数据流

```
Design/Tables/shops/shops.csv
        │ import
        ▼
Data/Shops/*.tres（ShopData）
        │ ShopNode.shop_data
        ▼
ShopRuntime.generate()
  ├─ 按稀有度权重抽卡牌（排除大小王 / 默认排除普通牌）
  ├─ 按稀有度权重抽技能
  ├─ ShopPricing 随机定价
  └─ 随机打折
        ▼
ShopPanel（卡牌 / 技能 / 删卡 / 刷新）
        │ 交易
        ▼
CharacterStats（金币 / draw_pile / skill_slots）
RunState.shop_state（货架 / 售罄 / 刷新 / 删卡次数）
```

---

## 2. 商店配置 `shops.csv`

文件：`Design/Tables/shops/shops.csv`

| 列 | 含义 |
|---|---|
| `id` | 商店 id（也是 `.tres` 文件名） |
| `display_name` | 显示名 |
| `card_offer_count` | 卡牌商品数量 |
| `skill_offer_count` | 技能商品数量 |
| `include_normal_cards` | 是否允许 A~10 普通牌进卡池 |
| `card_rarity_weights` | 卡牌稀有度权重，如 `Common:50\|Uncommon:35\|Rare:13\|Legendary:2` |
| `skill_rarity_weights` | 技能稀有度权重 |
| `sale_chance` | 每件商品打折概率（0~1） |
| `sale_ratio` | 打折力度（0.5 = 半价） |
| `reroll_cost` / `reroll_growth` / `max_rerolls` | 刷新费用 / 每次涨价 / 最大次数（-1 = 无限） |
| `remove_enabled` | 是否启用删卡 |
| `remove_cost` / `remove_growth` / `max_removes` | 删卡费用 / 每次涨价 / 最大次数 |

初始数据：

```csv
hermit_shop,流浪商人,3,1,FALSE,Common:50|Uncommon:35|Rare:13|Legendary:2,Common:60|Uncommon:30|Rare:10,0.2,0.5,3,2,3,TRUE,5,5,1
```

---

## 3. ShopRuntime

文件：`Core/Shop/shop_runtime.gd`

| 方法 | 作用 |
|---|---|
| `setup(cfg, seed)` | 按种子生成随机货架 |
| `restore(cfg, dict)` | 从 `RunState.shop_state` 恢复 |
| `to_dict(node_id)` | 导出存档结构 |
| `buy(index, stats)` | 买卡 / 买技能（技能直接替换其 `slot` 对应槽位） |
| `reroll(stats)` | 扣钱并重新生成货架 |
| `remove_card(card, stats)` | 从 draw_pile 移到 destroyed_pile |

商品条目：

```gdscript
{ "type": "card"|"skill", "id": String, "price": int, "sold": bool, "is_sale": bool, "slot": String }
```

生成规则：

- 卡池：`card_registry` 中所有非大小王卡牌；`include_normal_cards=false` 时排除 A~10。
- 技能池：`skill_registry` 中 `get_slot_name()` 非空的技能（含草案技能）；`single_slash` 这类没有槽位的技能不会进商店。
- 同一商店内不重复抽取同一 id。
- 价格：`ShopPricing.roll_price(rarity)`，再按 `sale_chance` 随机打折。

---

## 4. UI

文件：`Scenes/Exploration/shop_panel.gd` / `.tscn`

| 区域 | 行为 |
|---|---|
| 卡牌 | 显示 `花色点数 + 名字`、价格、购买/售罄 |
| 技能 | 显示技能名 + 稀有度 + 它对应的槽位；购买后**直接顶替该槽位的当前技能**，不能移动槽位 |
| 删除卡牌 | 下拉选择 draw_pile 中任意一张牌；**每个商店只能删一次** |
| 刷新货架 | 按配置扣钱、重新生成、重置售罄 |
| 离开 | 清空 `RunState.shop_state` 并保存 |

技能槽位：

- `Skill.slot` 显式指定（单张花色技能必须填 `SPADE` / `HEART` / `CLUB` / `DIAMOND`）。
- 留空时由 `pattern_type` 推导（`PAIR` → `PAIR`，`FLUSH` → `FLUSH`）。
- 商店购买 = 直接替换该槽位当前技能；不能把技能移到别的槽位。
- 当前槽位已经是该技能时，按钮显示“已拥有”。

---

## 5. 存档

`RunState.shop_state`：

```json
{
  "node_id": "hermit_shop",
  "offers": [{ "type": "card", "id": "spades_k_venomfang", "price": 12, "sold": false, "is_sale": false }],
  "rerolls_used": 0,
  "removes_used": 0
}
```

- 进入商店时：如果 `shop_state.node_id == 当前节点`，恢复；否则按 `run_seed ^ node_id.hash()` 生成。
- 每次购买/刷新/删卡后：写入 `shop_state` 并 `SaveManager.save_game()`。
- 离开商店：清空 `shop_state` 并保存。

---

## 6. 经济

- `campaigns.starting_gold = 20`。
- `RunManager._grant_battle_rewards()`：
  - `BattleNode.rewards_gold > 0` → 用固定值。
  - 否则回退到 `BattleConfig.get_gold_reward()`（`gold_reward_min/max`）。
- 商店价格由稀有度决定：Common 5±1 / Uncommon 8±2 / Rare 12±3 / Legendary 20±4。

---

## 7. 验证

```powershell
$GD = "D:\En\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"

& $GD --headless --path "D:\Creation\WvsC" --quit-after 3000 "res://tests/test_shop_runtime.tscn"
& $GD --headless --path "D:\Creation\WvsC" --quit-after 5000 "res://tools/csv_cli.tscn" -- import all --dry
```

`test_shop_runtime` 覆盖：

- 随机货架数量/类型/价格
- 同种子确定性
- 买卡 / 重复购买失败
- 买技能 → 替换 PAIR 槽位
- 刷新 / 删卡
- `to_dict` / `restore`
- `RunState.shop_state` 存档
- 初始金币 20
- 商店节点引用 ShopData
- ShopPanel UI 冒烟

---

## 8. 已知限制

1. 卡池排除大小王（唯一性）；如果以后要卖大小王，需要先设计重复/唯一规则。
2. 技能池包含当前已绑定的技能；商店只会顶替技能 `slot` 对应的当前技能，**不能移动槽位**；如果该槽位已经是同一技能，按钮显示“已拥有”。
3. 删卡不限制最低牌组数量，也允许删除特殊牌；**每个商店最多删 1 次**。
4. 遗物系统暂不计划实现；商店不包含遗物商品。
5. 没有战斗奖励选择 UI；金币仍是自动发放。
6. 商店 UI 是运行时动态构建的简单列表，卡面/悬停详情还没有。
