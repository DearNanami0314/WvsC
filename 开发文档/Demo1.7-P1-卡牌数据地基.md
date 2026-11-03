# Demo 1.7 P1 — 卡牌数据地基

> 状态：**P1 完成**（1.7 的后续阶段：技能 / 商店）
> 验证：`import all --dry` 全表 0 差异；26/26 测试通过
> 上游：`Demo1.6.md`（架构、效果系统、查询层）

---

## 1. 这次改了什么

| 类别 | 变更 |
|---|---|
| 普通牌 | A~10 不再程序生成，40 张全部写入 `cards.csv`，生成独立 `.tres` |
| 初始牌组 | `CharacterData.base_deck` → `starting_deck`；由角色显式列出开局的全部牌 |
| 牌组构建 | `DeckFactory.build_character_deck()` 只读 `starting_deck`，不再自动追加所有特殊牌 |
| id | 普通牌改用可读 id：`spades_a` / `spades_2` … `diamonds_10` |
| 旧存档 | `get_card_by_id()` 兼容旧 id：`0_1` → `spades_a`，`3_10` → `diamonds_10` |
| 稀有度 | `CardData.rarity`：Common / Uncommon / Rare / Legendary |
| 价格 | `Core/Shop/shop_pricing.gd`：5±1 / 8±2 / 12±3 / 20±4 |
| 新卡 | 新增 7 张特殊牌（见 §3），**不进初始牌组** |
| 旧钩子 | ♠J/♥J/♥Q/♦J 的硬编码改为 `passive_bonus` 效果 |
| hold 一次性 | `refresh_hold_effects(true/false)` + `battle_start_only` 参数 |
| 条件特殊牌 | `card_special_effects.csv` 增加 `parent` / `branch`，支持条件嵌套 |
| UI | `CardUI` 增加小号名字标签，区分同花色点数的新旧版本 |

---

## 2. 卡牌数据现状

- `Design/Tables/cards/cards.csv`：**61 行**
  - 40 张普通牌（`Normal`）
  - 12 张旧 JQK（Demo 1.5 行为不变）
  - 2 张大小王
  - 7 张新增特殊牌
- `Design/Tables/characters/characters.csv`：
  - `starting_deck` = 40 普通 + 12 旧 JQK = **52 张**
  - 新 7 张不在其中，P1 阶段不可获得（等 P3 商店/奖励）
- `Generated/card_registry.gd`：61 条
- `Data/Cards/`：61 个 `.tres`

---

## 3. 新增的 7 张特殊牌

| id | 名称 | 类型 | 效果 | 稀有度 |
|---|---|---|---|---|
| `diamonds_j_bulwark` | 铁壁 | Hold | 战斗开始获得 2 护甲 | Common |
| `hearts_j_renew` | 回春 | Hold | 战斗开始回收 2 张牌 | Uncommon |
| `diamonds_q_focus` | 聚气 | Trigger | 随牌型打出时获得 1 层力量 | Uncommon |
| `diamonds_k_foresight` | 预见 | Active | 检视牌堆顶 3 张，选 1 张入手 | Uncommon |
| `clubs_k_breaker` | 破甲 | Active | 清除目标 5 点护甲 + 3 点伤害 | Uncommon |
| `spades_k_venomfang` | 毒牙 | Active | 4 层中毒 + 抽 1 张 | Rare |
| `hearts_k_bloodpact` | 血契 | Active | 抽牌堆 < 总牌数 1/3 → 回收 6；否则抽 2 + 2 层虚损 | Rare |

> 注意：本作 `heal` = 从弃牌堆回收牌，不是回 HP。战斗开始时弃牌堆通常为空，所以「回春」在首战可能无牌可回收。

---

## 4. 新机制

### 4.1 `passive_bonus`（牌库被动加成）

放在 `hold` 槽位的通用效果：

```csv
spades_j,1,hold,,,passive_bonus,,,,,"{""bonus_damage"":1}"
hearts_j,1,hold,,,passive_bonus,,,,,"{""bonus_heal"":1}"
hearts_q,1,hold,,,passive_bonus,,,,,"{""bonus_heal"":1}"
diamonds_j,1,hold,,,passive_bonus,,,,,"{""discard_retain"":1}"
```

运行时由 `BattleController.refresh_hold_effects()` 先归零、再按当前牌库重新求和。  
所以行为等价于旧硬编码，且不再依赖卡牌 id。

### 4.2 `battle_start_only`

`heal` / `block` / `draw` 支持：

```json
{"battle_start_only": true}
```

只有 `refresh_hold_effects(true)`（战斗开始）会执行；之后牌被销毁导致的重算（`false`）会跳过。

### 4.3 特殊牌条件嵌套

`card_special_effects.csv` 新列：

```csv
card_id,order,slot,parent,branch,effect,...
```

- `slot`：`hold` / `trigger` / `active`
- `parent`：父效果的 `order`（空 = 顶层）
- `branch`：`if_true` / `if_false` / `body` / `seq`

♥K 血契示例：

```csv
hearts_k_bloodpact,1,active,,,conditional,,,,,"{""condition"":""info.draw_pile_size * 3 < info.deck_total + info.hand_size""}"
hearts_k_bloodpact,2,active,1,if_true,heal,6,,,,
hearts_k_bloodpact,3,active,1,if_false,draw,2,,,,
hearts_k_bloodpact,4,active,1,if_false,apply_status,,2,,fraying,
```

---

## 5. 关键文件

| 主题 | 文件 |
|---|---|
| 卡牌数据 | `Design/Tables/cards/cards.csv` |
| 角色初始牌 | `Design/Tables/characters/characters.csv` |
| 特殊牌行为 | `card_special.csv` / `card_special_effects.csv` |
| 牌组构建 | `Deck/deck_factory.gd` |
| 被动加成 | `Core/Effects/passive_bonus_effect.gd` |
| hold 刷新 | `Battle/battle_controller.gd` |
| 卡牌 UI | `Scenes/CardUI/card_ui.gd` / `.tscn` |
| 定价 | `Core/Shop/shop_pricing.gd` |
| 回归测试 | `tests/test_p1_cards.gd` / `.tscn` |

---

## 6. 验证命令

```powershell
$GD = "D:\En\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"

& $GD --headless --path "D:\Creation\WvsC" --quit-after 5000 "res://tools/csv_cli.tscn" -- import all
& $GD --headless --path "D:\Creation\WvsC" --quit-after 5000 "res://tools/csv_cli.tscn" -- export all
& $GD --headless --path "D:\Creation\WvsC" --quit-after 5000 "res://tools/csv_cli.tscn" -- import all --dry
& $GD --headless --path "D:\Creation\WvsC" --quit-after 3000 "res://tests/test_p1_cards.tscn"
```

---

## 7. 已知限制

1. 新增 7 张特殊牌 P1 阶段**不可获得**，等 P3 商店/战斗奖励接线。
2. `heal` 仍是回收牌，不是回 HP；`caster_hp` 条件在玩家侧始终等于最大值。
3. 血契条件使用 `info.deck_total + info.hand_size`（抽牌堆 + 弃牌堆 + 销毁堆 + 手牌）。
4. `ShopPricing` 已就绪，但尚未接入商店（P3）。
5. `Demo1.5.md` 中 `base_deck` / `build_character_deck` 的描述已过时，以本文与 `Demo1.6.md` 为准。
