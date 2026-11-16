# Demo 1.7.2 — 变牌系统

> 基础：`Demo1.7.md`（卡牌/技能/商店）
> 状态：**实现完成**
> 验证：**30/30 测试通过**，CSV 全量往返 **0 差异**
> 当前规模：**66 卡牌 / 42 技能**

---

## 1. 目标

变牌是继“摸牌/弃牌”之后的第三个核心牌库操作：

- 改变一张牌的 **点数 / 花色**
- 或把整张牌 **替换成另一张牌**
- 变化可以持续到：**进入弃牌堆 / 战斗结束 / 抵达休息区 / 永久**

---

## 2. 已锁定的规则

| # | 规则 |
|---|---|
| 1 | 改点数/花色 **保留**特殊能力；只有 `become` 才替换能力 |
| 2 | 点数加减越界 **循环**（K+1=A，A-1=K） |
| 3 | `until_discard` 的变化在 **战斗结束时也失效** |
| 4 | 休息区 = **高塔**、**节制** 两个节点 |
| 5 | 大小王 **不能被变**，也不能作为 `become` 目标 |
| 6 | `become` 可以变成特殊牌（包括 1.7 新增的特殊牌） |
| 7 | 敌方威势牌可以变，但放到下一阶段 |

---

## 3. 架构

### 3.1 `CardTransform`

`Core/Cards/card_transform.gd`

```gdscript
enum Kind { SET_RANK, SET_SUIT, RANK_DELTA, BECOME_CARD }
enum Duration { UNTIL_DISCARD, END_OF_BATTLE, UNTIL_REST, PERMANENT }
```

### 3.2 `CardInstance` 变化层

`Core/Cards/card_instance.gd`

```gdscript
var base_card: CardData      # 原始模板
var transforms: Array = []   # 按施加顺序

func apply_transform(t) -> void
func expire_duration(duration: int) -> bool
func recompute() -> void
func is_transformed() -> bool
func get_base_id() -> String
```

规则：

- `SET_RANK` / `SET_SUIT` / `RANK_DELTA`：从 `base_card` 重算，保留 `special` / `card_type`。
- `BECOME_CARD`：**清空之前的变化**，身份/能力/类型/名字全部取目标牌。
- 普通牌的 `display_name` 跟随花色点数；特殊牌保留能力名。
- `id` 在改点数/花色时保持 base id；`become` 时变成目标 id。
- `refresh_hold_effects()` 会**先同步执行 `passive_bonus`**，再结算其他 hold 效果，避免 `heal` / `block` 的结果受牌堆顺序影响。

### 3.3 `CardTransformService`

`Core/Cards/card_transform_service.gd`

- `apply(card, transform)`：拒绝大小王 / 非法 `become` 目标，成功后发 `Events.card_transformed`。
- `expire_card(card, duration, emit_signal)`。
- `expire_cards(cards, duration, emit_signal)`。

---

## 4. 持续时间与失效点

| duration | 失效点 |
|---|---|
| `until_discard` | `DeckManager.discard_card()`；战斗结束再统一清一次 |
| `end_of_battle` | `BattleController` 战斗结束、`sync_after_battle()` 之前 |
| `until_rest` | `CharacterStats.on_rest()`（高塔/节制） |
| `permanent` | 不过期，随存档保存 |

补充：

- 已经躺在弃牌堆里的牌，施加 `until_discard` **不会立刻失效**，而是在它下一次进入弃牌堆时失效。
- 休息区通过 `StatEffect.is_rest = true` 标记；高塔、节制两个节点已开启。
- `CharacterStats.rest_at_bonfire()` 也会调用 `on_rest()`。

---

## 5. 效果 `transform_card`

`Core/Effects/transform_card_effect.gd`，别名 `transform_card`。

参数（全部在 `extra_params`）：

| 参数 | 值 |
|---|---|
| `source` | `hand` / `draw` / `discard` / `any` / `played` / `enemy` / `all_enemies` |
| `pick` | `choose` / `random` / `top` / `all` |
| `count` | 张数，支持 `count_expr` |
| `mode` | `set_rank` / `set_suit` / `rank_delta` / `become` / `copy_rank` |
| `rank` | `set_rank` 目标点数 1~13（越界循环） |
| `suit` | `set_suit` 目标花色，或 `choose` |
| `delta` | `rank_delta` 增减值（越界循环） |
| `card_id` | `become` 目标卡 id |
| `ref` | `copy_rank` 参照：`hand_first_excluding_played` |
| `duration` | `until_discard` / `end_of_battle` / `until_rest` / `permanent` |

选牌：

- `source=hand` + `pick=choose`：复用手牌区点选（`ChoiceService` 的 `hand_select`）。
- `draw` / `discard` / `any`：弹窗列表。
- `pick=top` / `random` / `all`：无需 UI。
- `suit=choose`：再弹一次四花色单选。
- `source=hand` / `any` 会**排除本次打出的牌**（`context.cards`），避免主动牌变到自己。
- `copy_rank`：复制手牌第一张的点数；`ref=hand_first_excluding_played` 会排除打出的牌。

**重要限制**：技能结算是“先识别牌型，再执行效果”，所以 `source=played` 的变牌不会改变当前这次牌型。想“变牌凑牌型”，请把效果放在主动牌/单张牌上，先打出它，再打非单张牌型。

---

## 6. 已加入的内容

### 6.1 正式批次（4 技能 + 4 K）

详见 `变牌内容-4技能4K-设计.md`。

| 内容 | 类型 | 效果 |
|---|---|---|
| `temper` 调律 | 技能（PAIR / Uncommon） | 选 2 张手牌点数 +1 直到弃牌；抽 2 |
| `mold` 塑形 | 技能（STRAIGHT / Uncommon） | 选 3 张手牌变成同一种自选花色直到弃牌；3 护甲 |
| `refract` 折射 | 技能（FLUSH / Rare） | 抽牌堆顶 3 张变成自选花色直到休息 |
| `genesis` 返璞 | 技能（FULL_HOUSE / Rare） | 选 1 张手牌永久变成 ♠A |
| `spades_k_assimilate` 同化 | 主动牌（♠K / Rare） | 1 张手牌点数变成手牌第一张的点数，直到战斗结束 |
| `hearts_k_revive` 回生 | 主动牌（♥K / Rare） | 弃牌堆 1 张变红桃直到休息；回收 3 |
| `clubs_k_corrode` 侵蚀 | 主动牌（♣K / Rare） | 敌方威势 1 张点数 -1 直到弃牌；易伤 2 |
| `diamonds_k_bastion` 坚垒 | 主动牌（♦K / Rare） | 全部手牌变方块直到弃牌；4 护甲 |

### 6.2 上一轮原型

| 内容 | 类型 | 效果 |
|---|---|---|
| `alchemy` 炼金 | 技能（PAIR / Uncommon） | 选 1 张手牌改任意花色，直到弃牌 |
| `transmute` 变形术 | 技能（FULL_HOUSE / Rare） | 选 1 张手牌变成「毒牙」，直到休息 |
| `jinx` 干扰 | 技能（FLUSH / Uncommon） | 随机把目标敌人威势中的 1 张牌改成红桃，直到弃牌 |
| `clubs_k_chameleon` 变色 | 主动牌（♣K / Rare） | 选 1 张手牌改任意花色，直到弃牌 |

这些都进商店池（技能池 / 卡池），不在初始牌组。

### 敌方威势牌

`source = enemy` / `all_enemies`：

- `enemy`：取 `enemy_target`（或 `targets[0]`）对应的 `EnemyController`，从 `_planned_hand` 取候选牌。
- `all_enemies`：取 `enemy_targets`（或 `BattleQuery.enemy_nodes`）的所有敌人。
- 变牌后自动 `replan()`，重算敌方行动计划并刷新卡条。
- 敌方牌进入弃牌堆时，`MonsterDeck.discard()` 同样让 `until_discard` 变化过期。

---

## 7. 存档

`CharacterStats._serialize_pile` 现在保存：

```json
{
  "id": "spades_k_venomfang",
  "base_id": "spades_5",
  "corrupted": false,
  "instance_id": "...",
  "transforms": [
    { "kind": "become_card", "duration": "until_rest", "card_id": "spades_k_venomfang", "value": null }
  ]
}
```

- 旧存档没有 `base_id` / `transforms` → 按无变化处理。
- `transforms` 只保存仍有效的类型；`until_discard` / `end_of_battle` 在战斗结束已清掉。

---

## 8. UI 刷新

- `Events.card_transformed(card, transform)`：`transform=null` 表示变化过期。
- `HandManager`：手牌被变 → 重发 `hand_changed`，手牌区与牌型提示刷新。
- `PileUI`：弃牌堆中被变的牌刷新对应卡面。
- `CardUI`：被变过的牌显示“变”小字标记。
- `BattleController`：生效牌库中的牌被变 → 重算持有效果（可能变成/不再是持有型）。
- `SituationPanel`：战斗中优先读 `DeckManager` 实时牌堆；监听 `skill_slots_changed` / `card_destroyed` / `card_transformed` / `deck_count_changed`，面板打开时实时刷新技能与持有型卡牌。

---

## 9. 测试

`tests/test_card_transform.tscn` 覆盖：

- 改花色 / 改点数 / 点数循环 / 特殊能力保留
- BECOME 替换、到期恢复、清空旧变化
- 叠加变化与部分过期
- `until_discard` / `end_of_battle` / `until_rest` / `permanent`
- 存档 / 读档
- 大小王拒绝
- `transform_card` 的 `top` / `all` / `choose` / `become` / `suit=choose`
- 变牌后牌型识别
- CardUI “变”标记
- 示例内容结构（炼金 / 变形术 / 变色）

全量测试：**30/30 通过**（含 `test_situation_panel`：购买技能/持有效果牌销毁后，情况面板实时刷新）。

---

## 10. 已知限制 / 下一步

1. `source=played` 不能改变当前牌型（结算顺序限制）；需要“先变后打”。
2. 敌方威势牌的 `pick=choose` 使用通用弹窗列表，不是直接点敌方卡条。
3. `become` 目前由 `card_id` 指定目标，不支持“玩家从候选牌里选目标”。
4. 上一轮 4 个原型仍在商店池，与正式批次共存；后续可用 `shopable` 标记或 tags 过滤撤下。
4. 新增 `class_name` 脚本后，headless 首次运行前建议先执行一次：
   ```powershell
   & $GD --headless --editor --quit --path "D:\Creation\WvsC"
   ```
   刷新全局类缓存。
