# Demo 1.8-P2 — 卡牌状态系统（设计稿）

> **状态**：P2 已实施（机制完成，未挂具体卡牌/技能）
> **基线**：1.8-P1（33/33 测试，怪物词条已完成）
> **范围**：给 `CardInstance` 增加通用「卡牌状态」；支持不能打出、打出时效果、持有时效果、三种持续时间
> **非目标**：奖励系统、时间条多阈值、新卡牌/技能内容批量填充

---

## 0. 一页结论

- 新增 **CardStatus（卡牌状态）**：挂在单张 `CardInstance` 上的运行时可移除效果，用来替代 `corrupted` 这种硬编码单例。
- 持续时间**直接复用** `CardTransform.Duration`：
  - `until_discard`（进入弃牌堆）
  - `end_of_battle`（战斗结束）
  - `until_rest`（休息点）
  - `permanent`（永久）
- 状态能力分三类：
  1. **不能打出**（`play_blocked`）
  2. **打出时触发效果**（`on_play`：自伤、护甲、治疗、抽牌……）
  3. **持有时持续效果**（`while_held`：手牌中 / 牌库中，如易伤）
- 数据仍然只改 CSV：`card_statuses.csv` + 触发器/效果子表；卡牌/技能用新效果 `apply_card_status` 施加。
- 新增测试 `test_card_status`，总数 33 → 34。

---

## 1. 名词与边界

| 概念 | 说明 | 与现有系统的关系 |
|---|---|---|
| **卡牌状态 CardStatus** | 挂在单张 `CardInstance` 上的可移除标记 + 触发效果 | 新模块 |
| **变牌 CardTransform** | 改点数/花色/整张替换 | 独立；可共存 |
| **腐蚀 corrupted** | 现有的布尔标记（伤害减半/额外弃牌） | P2 保留旧实现；后续可迁移成内置卡牌状态 |
| **JQK 持有型 hold** | 老的特殊牌效果，按牌库重算 | 独立；`while_held(deck)` 复用“重算 + source 前缀移除”思路 |

> 卡牌状态改变的是**这张牌怎么被打出/持有**；变牌改变的是**这张牌是什么**。两者互不覆盖。

---

## 2. 持续时间

复用 `Core/Cards/card_transform.gd` 的 `Duration` 枚举与字符串解析：

| 枚举 | CSV 写法 | 过期时机 | 实现位置 |
|---|---|---|---|
| `UNTIL_DISCARD` | `until_discard` | 该牌进入弃牌堆时 | `DeckManager.discard_card()` |
| `END_OF_BATTLE` | `end_of_battle` | 战斗结束 | `BattleController` 战斗结束统一清理 |
| `UNTIL_REST` | `until_rest` | 抵达休息点 | `CharacterStats.on_rest()` |
| `PERMANENT` | `permanent` | 永不 | 随存档保存 |
| `UNTIL_TURN_END` | `until_turn_end` | 玩家回合结束 | `PlayerController` TURN_END（污染迁移用） |

> `UNTIL_TURN_END` 是 P2 为「污染」迁移新增的一档；其它卡牌状态也可以使用。

> 与变牌一致的语义：`until_discard` 在“下一次进入弃牌堆”时失效；战斗结束也会统一清一次。

---

## 3. 状态能力

### 3.1 不能打出 `play_blocked`

- `CardStatusData.play_blocked = true`。
- **牌型辨识时把这张牌当作不存在**：`PatternEngine.detect()` 先过滤掉带 `play_blocked` 的牌；UI 预览与实际结算一致。
- 出牌时保留可打出的牌，锁定牌留在手牌、不参与本次牌型、不触发 ON_PLAY。
- 如果过滤后没有可打出的牌 → 本次出牌失败（返回 false）。
- UI：卡面显示红色「锁定」标记。

### 3.2 打出时效果 `on_play`

触发时机：**牌型技能结算之前**（已确认）。

可用效果（复用现有 `ConfiguredEffect`）：

| 示例 | 效果别名 | 说明 |
|---|---|---|
| `自伤` | `self_damage` | 走正常伤害管线（可被护甲/闪避抵挡），不是 HP 直扣 |
| 护甲 +1 | `block` | 目标 = 玩家自身 |
| 治疗 1 | `heal` | 本作 `heal` = 从弃牌堆回收，不是回 HP |
| 摸 1 张 | `draw` | 抽牌 |
| 施加状态 | `apply_status` | 如给玩家易伤/力量 |
| 变牌/环境等 | 其它别名 | 全部可用 |

> 如果确实要扣 `CharacterStats.current_hp`，另用 `hp_loss` 效果或直接走剧情接口；默认「伤害」按本作牌堆受伤处理。

### 3.3 持有时效果 `while_held`

- `scope = hand`：牌在**手牌**中时生效（已确认；P2 只做手牌）。
- 牌离开手牌（打出/弃掉/销毁）→ 立即移除该牌提供的状态。
- 效果通过给玩家施加状态实现，例如 `vulnerable 1` / `strength 1` / `thorns 1`。
- 状态来源标记：`cardstatus:hand:<instance_id>:<status_id>`
  - 同一张牌离开手牌 → 只移除它自己的来源；
  - 多张牌提供同名状态 → 按现有 `stack_aggregation` 汇总。
- **这些状态不按回合衰减**：`StatusComponent` 的衰减/净化逻辑跳过 `cardstatus:` 来源（与 `trait:` 一样）；由重算负责移除。
- 重算时机：
  - 战斗开始；
  - 手牌变化（`Events.hand_changed`）；
  - 卡牌状态本身变化后。

---

## 4. 数据模型

### 4.1 `CardStatusData`（Resource）

`CustomResources/card_status_data.gd`

```gdscript
class_name CardStatusData
extends Resource

@export var id: String = ""
@export var status_name: String = ""
@export_multiline var description: String = ""
@export var icon_path: String = ""          # 预留
@export var disposition: Disposition = Disposition.Neutral
@export var duration_default: String = "until_discard"  # CardTransform 的字符串写法
@export var play_blocked: bool = false
@export var while_held_scope: WhileHeldScope = WhileHeldScope.Hand
@export var stack_behavior: StackBehavior = StackBehavior.Refresh
@export var max_stacks: int = 1
@export var triggers: Array[CardStatusTrigger] = []
```

### 4.2 `CardStatusTrigger`（Resource）

`CustomResources/card_status_trigger.gd`

```gdscript
class_name CardStatusTrigger
extends Resource

enum Event {
	ON_PLAY,        # 打出这张牌时
	WHILE_HELD,     # 持有时（由重算路径驱动）
	ON_DRAW,        # 抽到时（预留）
	ON_DISCARD,     # 弃掉时（预留）
}

@export var event: Event = Event.ON_PLAY
@export var condition: String = ""          # 与技能条件同语法
@export var scope: int = 0                  # WHILE_HELD: 0=hand 1=deck
@export var timing: int = 0                 # ON_PLAY: 0=before 1=after
@export var effects: Array[ConfiguredEffect] = []
```

### 4.3 `CardStatusInstance`（RefCounted）

`Core/Cards/card_status_instance.gd`

```gdscript
class_name CardStatusInstance
extends RefCounted

var data: CardStatusData
var duration: int = CardTransform.Duration.UNTIL_DISCARD
var stacks: int = 1
var source: String = ""

func to_dict() -> Dictionary
static func from_dict(d: Dictionary) -> CardStatusInstance
```

### 4.4 `CardInstance` 扩展

`Core/Cards/card_instance.gd`

```gdscript
var statuses: Array = []   # Array[CardStatusInstance]

func has_card_status(id: String) -> bool
func get_card_status(id: String) -> CardStatusInstance
func apply_card_status(inst: CardStatusInstance) -> void
func expire_card_status_duration(duration: int) -> bool
```

---

## 5. CSV

### 5.1 `card_statuses.csv`

```csv
id,status_name,description,icon_path,disposition,duration_default,play_blocked,while_held_scope,stack_behavior,max_stacks
```

示例（仅说明格式，不落正式卡牌）：

```csv
cursed_lock,封印,这张牌无法打出，直到进入弃牌堆。,Negative,until_discard,TRUE,hand,refresh,1
painful,刺痛,打出时对自己造成 1 点伤害。,Negative,until_discard,FALSE,hand,refresh,1
brittle,脆弱,在手牌中时，你获得 1 层易伤。,Negative,until_discard,FALSE,hand,refresh,1
blessed,祝福,打出时获得 1 点护甲。,Positive,until_discard,FALSE,hand,refresh,1
nourishing,滋养,打出时回收 1 张牌。,Positive,until_discard,FALSE,hand,refresh,1
insight,洞见,打出时摸 1 张牌。,Positive,until_discard,FALSE,hand,refresh,1
```

> `disposition` 用现有 `StatusData.Disposition` 的字符串（Positive/Negative/Neutral）；`duration_default` 用 `CardTransform.duration_from_string` 的写法。

### 5.2 `card_status_triggers.csv`

```csv
status_id,order,event,condition,scope,timing
painful,1,On Play,,,Before
brittle,1,While Held,,Hand,
blessed,1,On Play,,,Before
nourishing,1,On Play,,,Before
insight,1,On Play,,,Before
```

### 5.3 `card_status_trigger_effects.csv`

```csv
status_id,trigger_order,order,effect,amount,stacks,damage_type,status,extra_params
painful,1,1,player_damage,1,,,,
brittle,1,1,apply_status,,1,,vulnerable,
blessed,1,1,block,1,,,,
nourishing,1,1,heal,1,,,,
insight,1,1,draw,1,,,,
```

### 5.4 Schema

- 新增表 `card_statuses`（script `CardStatusData`，folder `Data/CardStatuses/`，registry）。
- 子表 `card_status_triggers.csv`（script `CardStatusTrigger`）→ `card_status_trigger_effects.csv`（`_effect_child`）。
- 新效果别名：
  - `apply_card_status`
  - `cleanse_card_status`
- `registry_specs()` 增加 `Data/CardStatuses/`。

---

## 6. 运行时服务

`Core/Cards/card_status_service.gd`（static，RefCounted）

```gdscript
# 施加 / 移除 / 过期
static func apply(card, data: CardStatusData, duration: int = -1, stacks: int = 1, source: String = "") -> bool
static func remove(card, status_id: String) -> bool
static func expire_card(card, duration: int) -> bool
static func expire_cards(cards: Array, duration: int) -> int
static func has(card, status_id: String) -> bool
static func is_play_blocked(card) -> bool

# 触发
static func trigger_on_play(cards: Array, context: Dictionary) -> void   # async
static func refresh_while_held(player_controller, deck_manager, hand_manager) -> void

# 存档
static func serialize_statuses(card) -> Array
static func deserialize_statuses(card, arr: Array) -> void
```

### 6.1 施加

- 同一状态已存在：`refresh`（刷新 duration）或 `stack`（叠层，受 `max_stacks` 限制）。
- 发出 `Events.card_status_changed(card, status)`。
- 若状态是 `while_held`，立即触发一次重算。

### 6.2 ON_PLAY

```text
PlayerController.request_skill_cast(cards)
  → 检查 play_blocked（任意一张 → 拒绝整次出牌）
  → await CardStatusService.trigger_on_play(cards, context)   # before
  → skill_resolver.resolve_played_cards(...)
  → for each card: play_card(card)   # 进入弃牌堆 → until_discard 过期
```

- 每个状态的 effects 走独立 `EffectStack`（与技能同一个 stack，LIFO 压入）。
- context：

```gdscript
{
  "source": "card_status:<status_id>",
  "source_node": player,
  "targets": [player],
  "player_controller": ...,
  "deck_manager": ...,
  "hand_manager": ...,
  "effect_stack": ...,
  "character_stats": ...,
  "card": card,
  "cards": cards,
  "vars": {},
}
```

### 6.3 WHILE_HELD 重算

```text
refresh_while_held():
  player.StatusComponent.remove_by_source_prefix("cardstatus:hand:")
  player.StatusComponent.remove_by_source_prefix("cardstatus:deck:")
  for card in hand:            # scope hand
      for status in card.statuses where trigger.event == WHILE_HELD and scope == hand:
          push apply_status effects with source_id = "cardstatus:hand:<iid>:<sid>"
  for card in draw+discard:    # scope deck
      ... source_id = "cardstatus:deck:<iid>:<sid>"
```

- 由 `CardStatusService` 直接调用 `StatusComponent.apply_status`（同步），不走效果栈。
- 施加的状态带 `duration = -1`、`decays_caster_turn` 被 `cardstatus:` 前缀跳过。
- 注意防重入：重算前先移除旧来源，再重新施加；不要在 `statuses_changed` 回调里再次触发重算。

---

## 7. 效果别名

### 7.1 `apply_card_status`

参数（`extra_params`）：

| 参数 | 值 |
|---|---|
| `status_id` | 卡牌状态 id |
| `source` | `hand` / `draw` / `discard` / `played` / `any` |
| `pick` | `choose` / `random` / `top` / `all` |
| `count` | 张数（支持 `count_expr`） |
| `duration` | 可选覆盖：`until_discard` / `end_of_battle` / `until_rest` / `permanent` |
| `stacks` | 层数（默认 1） |

- 候选收集/选择逻辑复用 `transform_card` 的 `source/pick` 语义（排除大小王、`hand` 排除本次打出的牌）。
- 示例：给随机 1 张手牌挂“封印，直到弃牌堆”。

### 7.2 `cleanse_card_status`

参数：

| 参数 | 值 |
|---|---|
| `source` | 同上 |
| `pick` | 同上 |
| `count` | 张数 |
| `disposition` | `negative` / `all`（默认 negative） |
| `status_ids` | 可选，限定状态 id 列表 |

---

## 8. 引擎介入点

| 文件 | 改动 |
|---|---|
| `Core/Cards/card_instance.gd` | + `statuses` + 增删/过期方法 |
| `Core/Cards/card_status_instance.gd` | **新增** |
| `Core/Cards/card_status_service.gd` | **新增** |
| `CustomResources/card_status_data.gd` | **新增** |
| `CustomResources/card_status_trigger.gd` | **新增** |
| `Core/Effects/apply_card_status_effect.gd` | **新增** |
| `Core/Effects/cleanse_card_status_effect.gd` | **新增** |
| `Deck/deck_manager.gd` | `discard_card()` 进入弃牌堆前过期 `UNTIL_DISCARD` |
| `Battle/player_controller.gd` | 出牌前 blocked 检查；`trigger_on_play`；手牌变化后重算 while_held |
| `Battle/battle_controller.gd` | 战斗开始/牌堆变化重算 while_held；战斗结束过期 `END_OF_BATTLE` |
| `Core/Character/character_stats.gd` | `on_rest()` 过期 `UNTIL_REST`；存档序列化 statuses |
| `Core/Status/status_component.gd` | 衰减/净化跳过 `cardstatus:` 来源（while_held 施加的状态） |
| `Core/Effects/cleanse_effect.gd` | 跳过 `cardstatus:` 来源（由重算管理） |
| `Scenes/CardUI/card_ui.gd` | 显示状态徽标、锁定样式、tooltip |
| `Scenes/UI/hand_ui.gd` | 把 CardInstance.statuses 传给 CardUI；订阅状态变化刷新 |
| `Global/events.gd` | + `card_status_changed(card, status)`、可选 `card_play_blocked(card, status_id)` |
| `addons/csv_tres/core/csv_schema.gd` | 新表 + 两个别名 + registry |
| `Design/Tables/card_statuses/*.csv` | **新增** |
| `tests/test_card_status.gd/.tscn` | **新增** |

---

## 9. 与现有系统的关系

### 9.1 腐蚀 `corrupted`（本轮迁移）

- `corrupted` 不再只是布尔硬编码，而是 **内置卡牌状态** `corrupted`（duration = `until_turn_end`）。
- `CardInstance.corrupted` 保留为**兼容属性**：
  - getter：检查是否存在 `corrupted` 卡牌状态；
  - setter：施加/移除该状态。
- 旧调用点（`CorruptionEffect`、腐化词条、`PlayerController`、`CardUI`、存档）继续读 `corrupted`，行为不变。
- `PlayerController._cleanse_all_corruption()` 改为按 `UNTIL_TURN_END` 过期卡牌状态；污染/其它临时状态统一净化。
- 旧存档只有 `corrupted: true`、没有 `statuses` → 读档时补施加 `corrupted` 状态。

### 9.2 变牌

- 变牌改变身份；卡牌状态继续存在（除非后续给状态加 `clear_on_become`）。
- `BECOME_CARD` 不清理 `statuses`。
- 存档同时保存 `transforms` 与 `statuses`。

### 9.3 JQK 持有型

- JQK `hold` 继续由 `BattleController.refresh_hold_effects()` 管理。
- 新 `while_held(deck)` 用相同的“重算 + source 前缀移除”思路，但走 `CardStatusService`，互不干扰。

### 9.4 状态系统

- `while_held` 施加的是真实的玩家状态（vulnerable/strength/...），所以会出现在状态栏、参与伤害结算。
- 这些状态带 `cardstatus:` 来源：
  - 不随回合衰减；
  - 不被 `cleanse` 移除（由重算负责）；
  - 卡牌离开手牌/牌库时立即移除。

---

## 10. 示例（不落正式数据）

| 状态 | 能力 | 持续时间 |
|---|---|---|
| 封印 | 不能打出 | 直到弃牌堆 |
| 刺痛 | 打出时对自己造成 1 点伤害 | 直到弃牌堆 |
| 脆弱 | 在手牌中时，你获得 1 层易伤 | 直到弃牌堆 |
| 祝福 | 打出时获得 1 点护甲 | 直到弃牌堆 |
| 滋养 | 打出时回收 1 张牌 | 直到弃牌堆 |
| 洞见 | 打出时摸 1 张牌 | 直到弃牌堆 |
| 战痕 | 在牌库中时，你获得 1 层力量 | 战斗结束 |

> 本轮只建机制；是否给现有卡牌/技能挂这些状态，等机制验收后再单独做内容。

---

## 11. 测试计划

新增 `tests/test_card_status.gd` + `.tscn`（33 → 34）：

1. **数据**：卡牌状态定义/注册表可加载。
2. **施加/刷新/叠层**：同一状态 refresh/stack 行为正确。
3. **持续时间**：
   - `until_discard`：手牌 → 弃牌后状态消失；
   - `end_of_battle`：调用过期服务后消失；
   - `until_rest`：`CharacterStats.on_rest()` 后消失；
   - `permanent`：保留。
4. **不能打出**：带 `play_blocked` 的牌让 `request_skill_cast` 返回 false，且不结算技能。
5. **ON_PLAY**：自伤（玩家弃牌）、护甲 +1、治疗（回收）、摸牌 1 张。
6. **WHILE_HELD(hand)**：牌在手牌 → 玩家获得易伤；移出手牌 → 易伤移除。
7. **WHILE_HELD(deck)**：牌在抽牌堆 → 玩家获得力量；移出牌库 → 移除。
8. **存档往返**：`CardInstance.statuses` 序列化/反序列化一致。
9. **CSV**：`import all --dry` 新增卡牌状态 0 差异；`test_csv_roundtrip` 自动覆盖新表。

---

## 12. 实施顺序

1. 数据层：`CardStatusData` / `CardStatusTrigger` / `CardStatusInstance` / CSV / schema / registry。
2. `CardInstance.statuses` + 序列化。
3. `CardStatusService`：施加/移除/过期/存档。
4. 效果：`apply_card_status` / `cleanse_card_status`。
5. 引擎接入：弃牌、战斗结束、休息、出牌、重算、状态来源跳过。
6. UI：卡面徽标、锁定样式、tooltip。
7. 测试 + 全量回归（34/34 + CSV 0 差异）。

---

## 13. 一句话

> 卡牌状态是“挂在单张牌上的可移除效果”：不能打出、打出时触发、持有时生效；持续时间复用变牌的四档；数据走 CSV，运行时由 `CardStatusService` 统一施加/过期/重算。

---

## 14. 已确认决策

1. **“持有时”范围**：手牌（P2 只做手牌）。
2. **ON_PLAY 时机**：牌型技能结算之前。
3. **不能打出**：牌型辨识时该牌当作不存在；可打出的牌继续组牌型，锁定牌留在手牌。
4. **腐蚀迁移**：本轮把 `corrupted` 迁移为内置卡牌状态（保留 `CardInstance.corrupted` 兼容属性）。
5. **“对自己造成伤害”**：走正常伤害管线（`BattleAPI.deal_damage`），可被护甲/闪避抵挡；扣光手牌后按现有失败条件处理。

---

## 15. 实施记录（2026-11-17）

### 验证结果

```text
测试：34 / 34 ALL PASS（新增 test_card_status）
CSV：card_statuses 7
     import all --dry：全部 0 新增 / 0 修改 / 0 删除
```

### 新增文件

| 文件 | 说明 |
|---|---|
| `CustomResources/card_status_data.gd` | 卡牌状态定义 |
| `CustomResources/card_status_trigger.gd` | 状态触发器 |
| `Core/Cards/card_status_instance.gd` | 状态运行时实例 |
| `Core/Cards/card_status_service.gd` | 施加/移除/过期/ON_PLAY/持有时重算 |
| `Core/Cards/card_status_effect_util.gd` | 候选/选择工具 |
| `Core/Effects/apply_card_status_effect.gd` | `apply_card_status` |
| `Core/Effects/cleanse_card_status_effect.gd` | `cleanse_card_status` |
| `Core/Effects/self_damage_effect.gd` | `self_damage` |
| `Design/Tables/card_statuses/*.csv` | 7 个状态定义 + 触发器 + 效果 |
| `Data/CardStatuses/*.tres` | 生成的状态资源 |
| `Generated/card_status_registry.gd` | 状态注册表 |
| `tests/test_card_status.gd/.tscn` | 回归测试 |

### 修改文件

- `Core/Cards/card_instance.gd`：`statuses`、`corrupted` 兼容属性、增删/过期/存档方法
- `Core/Cards/card_transform.gd`：+ `UNTIL_TURN_END`
- `Core/Pattern/pattern_engine.gd`：牌型辨识过滤 `play_blocked`
- `Battle/player_controller.gd`：出牌前过滤锁定牌、ON_PLAY 触发、手牌持有时重算、回合末状态过期
- `Battle/battle_controller.gd`：战斗结束过期卡牌状态
- `Deck/deck_manager.gd`：进入弃牌堆时过期 `until_discard`
- `Core/Character/character_stats.gd`：休息点过期 `until_rest`；存档 `statuses`
- `Core/Status/status_component.gd`：`cardstatus:hand:` 来源不衰减
- `Core/Effects/cleanse_effect.gd`：跳过 `cardstatus:hand:`
- `Global/events.gd`：+ `card_status_changed`
- `Scenes/CardUI/card_ui.gd` / `Scenes/UI/hand_ui.gd`：状态徽标/锁定/刷新
- `addons/csv_tres/core/csv_schema.gd`：新表 + 3 个别名 + registry

### 关键实现细节

1. **污染迁移**：`corrupted` 变成内置卡牌状态（`until_turn_end`）；`CardInstance.corrupted` 保留为读写该状态的兼容属性，旧调用点与旧存档不受影响。
2. **锁定牌**：`PatternEngine.detect_all` 先过滤 `play_blocked`；`PlayerController` 也只把可打出的牌送进技能结算。锁定牌留在手牌。
3. **持有时**：只做手牌；`cardstatus:hand:` 来源的玩家状态不衰减/不被驱散，手牌变化时整体重算。
4. **打出时**：`trigger_on_play` 在牌型技能之前执行；自伤走 `BattleAPI.deal_damage`，吃护甲/闪避。
5. **示例状态**：`card_statuses.csv` 里的 6 个示例仅作为机制样例，**没有挂到任何现有卡牌/技能**。

### 后续使用

在 `skill_effects.csv` 里给技能加一行：

```csv
skill_id,order,parent,slot,effect,amount,stacks,damage_type,status,extra_params
my_skill,1,,,apply_card_status,,,,,"{""status_id"":""cursed_lock"",""source"":""hand"",""pick"":""random"",""count"":1,""duration"":""until_discard""}"
```

> 填完后 `import all --dry` 应显示 `skills` 修改，再 `import all`。
