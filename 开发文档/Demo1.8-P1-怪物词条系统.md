# Demo 1.8-P1 — 怪物词条系统（设计稿 v2）

> **状态**：P1 已实施（机制完成，未落怪物数值）
> **基线**：1.7.x（32/32 测试通过，CSV 0 差异）
> **范围**：9 个怪物词条 + 数据结构 + 运行时 + UI + 回归测试
> **非目标**：奖励系统（P2/P3）、时间条多阈值（P4）、新卡牌/技能内容（后续 P）

---

## 0. 一页结论

- **词条是敌人的永久被动标签**，不进 `StatusComponent` 的常规状态流（不被净化/驱散/层数衰减误伤），但弱点/抗力/免疫词条会**落地成 1.7 的通用状态**。
- 每个敌人挂一个 `EnemyTraitComponent`，负责：持有词条、按事件派发给 handler、提供死亡拦截/回合补算等引擎接口。
- **全部 9 个词条用 handler 实现**（时机敏感、参数化），去掉上一版的通用钩子表，减少一层配置与结算栈风险。
- 数据仍然只改 CSV：
  - `enemy_traits.csv`：词条定义（id / 名称 / 描述 / 图标 / handler）
  - `enemies.csv`：新增 `traits` 列，JSON 写法，支持**按敌人传参**（弱点 5 灼烧 / 抗力 3 毒素 / 免疫 物理）
- 新增 `亡魂` 状态、`force_death` 效果、`physical` 伤害组绑定、`EnemyTraitComponent`、7 个 handler、词条 UI。
- 新增测试 `test_enemy_traits`，总数 32 → 33。

### 词条总表

| id | 名称 | 触发时机 | 效果 | handler |
|---|---|---|---|---|
| `ambush` | 突袭 | 战斗开始、玩家第 1 回合前 | 完整执行一次「摸牌 + 行动」 | `ambush` |
| `tough` | 强韧 | 该敌人回合结束 | 自身负面状态额外 -N 层 | `tough` |
| `undying` | 不死 | 首次受到致命伤害 | HP 归 0 + 施加「亡魂」；亡魂期间不死，消散时死亡 | `undying` |
| `corrode` | 腐蚀 | 该敌人造成伤害、护甲吸收前 | 目标护甲 -N | `corrode` |
| `corrupt` | 腐化 | 该敌人受伤后累计，玩家回合结束（净化后） | 随机污染玩家弃牌堆 N 张 | `corrupt` |
| `whisper` | 低语 | 玩家回合开始 | 弃玩家抽牌堆顶 N 张 | `whisper` |
| `weakness` | 弱点 | 战斗开始 | 施加「弱点」状态：指定伤害类型 +N | `damage_interaction` |
| `resistance` | 抗力 | 战斗开始 | 施加「抗力」状态：指定伤害类型 -N | `damage_interaction` |
| `immunity` | 免疫 | 战斗开始 | 施加「免疫」状态：指定伤害类型 | `damage_interaction` |

> 弱点/抗力/免疫是**参数化词条**：同一套 handler，按敌人传入 `damage_type` 与 `amount`，不新增词条行。

### 候选分配（本轮不落表，仅备选）

> 本轮只做机制，`enemies.csv` 的 `traits` 全部留空；以下仅为后续数值阶段的候选。

| 敌人 | 词条 |
|---|---|
| 被侵蚀的村民 `villager` | `弱点 5 灼烧`（教学：让玩家看到弱点生效） |
| 深潜者仆从 `deep_one` | `突袭` + `腐蚀 2`（对应「伏击」战斗） |
| 狂信者祭司 `fanatic_priest` | `强韧 1` + `低语 1` + `抗力 3 毒素` |
| 千面之魔触须 `boss_tentacle` | `不死` + `腐化 1` + `免疫 心灵`（见 §9 待确认：是否改为「免疫 物理」） |

---

## 1. 逐条规则与边界

### 1.1 突袭 `ambush`

**规则**

- 战斗开始、`TurnManager.start_player_turn()` 之前触发。
- 正常回合里怪物的「摸牌」与「行动」是分开的（玩家回合开始摸牌规划、敌方回合执行）；突袭必须在此时**连续完成一次完整的摸牌 + 行动**：
  ```
  await ctrl.plan_turn()        # 抽威势 + 规划 + 显示牌条
  await ctrl.execute_action()   # 结算技能 + 收尾
  ```
- 多个突袭敌人按 `BattleConfig.action_order` 依次执行。
- 之后照常进入玩家回合 1；玩家回合开始时它们会再次摸牌规划，敌方回合正常执行。

**边界**

- 该次行动**不推进时间条**（没有 `turn_started(ENEMY)`）。
- 突袭行动中敌人死亡：照常死亡；若玩家死亡，战斗立即失败，不再进入玩家回合。
- 每场战斗只触发一次。

### 1.2 强韧 `tough`

**规则**

- 在该敌人的回合结束、所有敌人行动完毕后触发。
- 对该敌人身上所有 `disposition = Negative` 的状态：层数 -N（默认 1），归零移除。
- 多个同名状态实例（如不同伤害类型的弱点）分别处理。

**边界**

- 遵守 `decay_delay`：`delay > 0` 时本次跳过并消耗 1 点 delay。
- 不改变 `tick_decay` 的既有结算；中毒在自身回合开始 tick，强韧在回合末再额外减 N 层。
- 只处理自身负面状态，不影响玩家。
- 不改 `当前词条` 自身（词条不是状态）。

### 1.3 不死 `undying`

**规则（按你的修正）**

- 每场战斗限一次。
- 该敌人第一次受到致命伤害时：
  1. 伤害照常结算，HP **归 0**；
  2. 施加状态 **「亡魂」**（`undying_spirit`）；
  3. 亡魂存在期间，即使 HP 为 0 也**不死亡**，仍可正常行动；
  4. 亡魂消散时，该敌人立即死亡（正常广播 `enemy_died`）。
- 亡魂的持续时间（内部 `remaining_turns`，在携带者回合开始 -1）：
  - **致命伤害发生在玩家回合** → 施加 `duration = 2`：
    敌方回合开始 2→1（仍存活，正常行动一次）→ 下个敌方回合开始 1→0 消散死亡。
  - **致命伤害发生在敌方回合** → 施加 `duration = 1`：
    本次行动照常完成 → 下个敌方回合开始 1→0 消散死亡。
  - 两种情况都恰好再获得**一次**敌方行动，符合「再行动一轮」。
  - handler 通过 `TurnManager.current_side`（或组件记录的最后 `turn_started` 侧别）判断当前侧别。
- 亡魂期间：
  - `EnemyLifeComponent.is_dead()` 返回 `false`；
  - 不能被治疗（`heal` 在 HP ≤ 0 时直接返回 0）；
  - 仍可被攻击；再次受到致命伤害不会提前死亡（亡魂先拦住）；
  - 闪避/即死等不影响亡魂（即死对 HP=0 目标本来就不生效）。

**边界**

- 亡魂消散 → `on_remove_effects` 执行 `force_death`；`force_death` 无视 HP、直接置死并广播一次 `enemy_died`。
- 若它是最后一个敌人，胜利判定延后到它真正死亡之后（`DefeatRule` 现有逻辑自然满足）。
- 若战斗在亡魂消散前结束（玩家死亡等），不再处理。
- 亡魂不可驱散（`dispellable = FALSE`），且来源标记为 `trait:undying`，`cleanse` 会跳过 trait 来源状态。

### 1.4 腐蚀 `corrode`

**规则**

- 该敌人造成伤害时，在目标**护甲吸收之前**触发。
- 先对实际目标削除 N 点护甲（默认 2，不足削到 0），再走正常伤害结算。
- 只对该敌人作为伤害来源的伤害生效；状态/DoT 来源不触发。
- 不额外增加 HP 伤害，只影响护甲。

**边界**

- 目标无护甲：无效果。
- 无视护甲的伤害（`ignore_block`）不经过护甲，不触发。
- 通过同步 handler 直接调用 `BattleAPI.strip_block()`，**不经过效果栈**，保证时序。

### 1.5 腐化 `corrupt`

**规则**

- 该敌人受到伤害后（`final_amount > 0`）累计一次。
- 在**玩家回合结束、`_cleanse_all_corruption()` 之后**结算：随机污染玩家弃牌堆 N 张（默认 1）。
- 每回合最多污染 `max_per_turn` 张（默认 1），防止 AOE/多段伤害爆炸。
- 弃牌堆为空：本次不生效，不转移到手牌/抽牌堆。

**边界**

- 结算时若该敌人已真正死亡：跳过（亡魂期间算存活，会结算）。
- 延迟结算的原因：现有规则在玩家回合结束净化所有腐蚀。若立即污染弃牌堆，会被同回合净化掉。
- 污染只标记 `CardInstance.corrupted`，与现有腐蚀牌的「伤害减半 + 额外弃牌」完全一致。

### 1.6 低语 `whisper`

**规则**

- 每个玩家回合开始时触发（每个带该词条的敌人各一次）。
- 弃掉玩家抽牌堆顶 N 张牌，进入弃牌堆（`reason = "whisper"`），不销毁。
- 在抽牌阶段之前结算。
- 多个低语叠加。

**边界**

- 抽牌堆为空：无效果。
- 弃牌会触发 `card_discarded` 与 `until_discard` 变牌过期，和普通弃牌一致。

### 1.7 弱点 / 抗力 / 免疫（参数化）

**规则**

- 战斗开始时，按词条参数给敌人施加 1.7 已有的通用状态：
  - `weakness`：受到指定类型伤害 +N；
  - `resistance`：受到指定类型伤害 -N（最低 0）；
  - `immunity`：免疫指定类型伤害。
- 参数：
  - `damage_type`：`slash/pierce/blunt/burn/freeze/poison/force/psychic/radiant/necrotic`，或 **`physical`**（挥砍/穿刺/钝击三种全部）；
  - `amount`：弱点/抗力的数值（免疫忽略）。
- 状态为**常驻**（`duration = -1`），不带层数衰减；来源 `trait:<id>`，`cleanse` 不可驱散。

**示例**

```json
"traits": [
  {"id": "weakness", "damage_type": "burn", "amount": 5},
  {"id": "resistance", "damage_type": "poison", "amount": 3},
  {"id": "immunity", "damage_type": "physical"}
]
```

**新增：`physical` 伤害组绑定**

- 现状：`DamageTypes.normalize("physical")` → `slash`（旧数据兼容），所以状态里的 `damage_type=physical` 会被归一成挥砍。
- 为支持「免疫 物理」，在状态绑定层保留 `physical` 作为**伤害组标记**：
  - `StatusComponent.apply_status` / `_status_damage_type`：`physical` 原样保留；
  - `StatusComponent.get_status_value`：实例类型为 `physical` 时，命中所有 `DamageTypes.is_physical()` 类型；
  - `DamageTypes.display_name("physical")` → 「物理」。
- 伤害计算仍用 `normalize()`（`physical` → `slash`），不影响旧逻辑。

---

## 2. 数据模型

### 2.1 `EnemyData` 变更

`CustomResources/enemy_data.gd`：

```gdscript
@export_group("Traits")
## 词条实例（JSON 解析后的 Array，元素为 String 或 Dictionary）
## 例：["ambush", {"id":"weakness","damage_type":"burn","amount":5}]
@export var traits: Array = []
```

### 2.2 新增 `EnemyTraitData`

`CustomResources/enemy_trait_data.gd`：

```gdscript
class_name EnemyTraitData
extends Resource

@export var id: String = ""
@export var trait_name: String = ""
@export_multiline var description: String = ""
@export var icon_path: String = ""   # 预留，P1 不显示图标
@export var handler: String = ""     # 见 §3.3
```

### 2.3 `enemy_traits.csv`

`Design/Tables/enemy_traits/enemy_traits.csv`

```csv
id,trait_name,description,icon,handler
ambush,突袭,战斗开始时，该怪物先完成一次完整的摸牌与行动。,,ambush
tough,强韧,回合结束时，自身负面状态额外减少 1 层。,,tough
undying,不死,首次受到致命伤害时生命归零并进入亡魂；亡魂消散后死亡。,,undying
corrode,腐蚀,造成伤害时额外削减目标 2 点护甲。,,corrode
corrupt,腐化,受到伤害后，本回合结束时随机污染玩家弃牌堆 1 张牌。,,corrupt
whisper,低语,玩家每回合开始时，弃掉其抽牌堆顶 1 张牌。,,whisper
weakness,弱点,战斗开始时施加弱点：受到指定类型伤害时额外增加伤害。,,damage_interaction
resistance,抗力,战斗开始时施加抗力：受到指定类型伤害时减少伤害。,,damage_interaction
immunity,免疫,战斗开始时施加免疫：免疫指定类型伤害。,,damage_interaction
```

### 2.4 `enemies.csv` 增加 `traits`

列加在 CSV 末尾（CSV 工具的 `refs` 列统一追加在最后）。内容为 JSON：

- 本轮**只建机制、不落具体数据**：4 个现有敌人的 `traits` 全部为 `[]`。
- 格式示例（后续配置时参考）：

```json
["ambush", {"id": "weakness", "damage_type": "burn", "amount": 5}]
```

JSON 里的引号在 CSV 中需双写：

```csv
id,enemy_name,max_hp,might,skills,description,time_bar_start,time_bar_tick,time_bar_skill_id,has_phase_two,phase_two_hp_ratio,phase_two_time_bar_growth,traits
villager,被侵蚀的村民,8,2,villager_bite|villager_frenzy,...,-1,1,,FALSE,0.5,0.0,[]
```

Schema：`enemies.refs.traits = {"mode": "json"}`，`registry` 增加 `Data/EnemyTraits/`。

### 2.5 新增状态「亡魂」

`statuses.csv` 增加一行：

```csv
id,status_name,description,max_stacks,stack_behavior,disposition,dispellable,flat_damage_reduction,tick_decay,decays_caster_turn,damage_interaction,damage_type_id,stack_aggregation
undying_spirit,亡魂,生命归零后仍可行动；消散时死亡。,1,Refresh,Neutral,FALSE,0,0,FALSE,None,,Sum
```

`status_remove_effects.csv`：

```csv
status_id,order,effect,amount,stacks,damage_type,status,extra_params
undying_spirit,1,force_death,,,,,
```

- 持续时间由 `undying` handler 在施加时决定：玩家回合致命 `2`，敌方回合致命 `1`（见 §1.3）。
- 图标占位：`status_bar_ui.gd` 的 `status_icon_map` 增加 `undying_spirit → berserk.png`。

### 2.6 新增/修改效果

| 效果 | 说明 |
|---|---|
| `force_death`（新增） | 对目标调用 `force_death()`；用于亡魂消散 |
| `corruption` | 不改（腐化 handler 直接操作弃牌堆） |
| `discard_from_draw` | 复用（低语 handler 直接操作抽牌堆，也可复用） |

`addons/csv_tres/core/csv_schema.gd`：

- `effect_alias_map()` 增加 `"force_death"`。
- 增加 `enemy_traits` 表定义（script `EnemyTraitData`，folder `Data/EnemyTraits/`，registry）。
- `enemies.refs.traits` 设为 `{"mode":"json"}`。
- `registry_specs()` 增加 `Data/EnemyTraits/`。

---

## 3. 运行时架构

### 3.1 `EnemyTraitComponent`

`Core/Traits/enemy_trait_component.gd`，`extends Node`，挂在 `Enemy` 根节点下。

```gdscript
class_name EnemyTraitComponent
extends Node

signal traits_changed

var assignments: Array = []   # [{data: EnemyTraitData, params: Dictionary, handler: EnemyTraitHandler}]

func setup(data: EnemyData, controller: EnemyController, player_controller: Node) -> void
func has_trait(id: String) -> bool
func wants_ambush() -> bool
func get_labels() -> Array[String]
func get_tooltip() -> String

func on_battle_start() -> void
func try_prevent_death(source: String) -> bool
func before_damage(source: String, target: Node, amount: int, damage_type: String) -> void
```

事件订阅（setup 时连接）：

| 信号 | 处理 |
|---|---|
| `Events.turn_started(side)` | 派发 `handler.on_turn_start(side)` |
| `Events.turn_ended(side)` | 派发 `handler.on_turn_end(side)`（PLAYER：腐化；ENEMY：强韧） |
| `Events.damage_dealt(source,target,amount,final,type)` | 来源是自己 → `on_damage_dealt`；目标是自己 → `on_damage_taken` |
| `Events.damage_incoming(source,target_node,amount,type)` | 来源是自己 → `before_damage` |
| `Events.enemy_died(index)` | 标记自身已死（腐化跳过） |

### 3.2 词条实例解析

`EnemyData.traits` 的每个元素：

- `String`：`{"id": 元素, "params": {}}`
- `Dictionary`：`id` 取出，其余键作为 `params`

通过 `Generated/enemy_trait_registry.gd` 查 `EnemyTraitData`，按 `handler` 字段实例化 handler。

### 3.3 Handler 注册

`Core/Traits/handlers/`，每个 handler `extends EnemyTraitHandler`（RefCounted）：

| handler | 文件 | 职责 |
|---|---|---|
| `ambush` | `ambush_trait.gd` | `wants_pre_battle_action() -> true` |
| `tough` | `tough_trait.gd` | 回合末衰减自身负面状态 |
| `undying` | `undying_trait.gd` | 致命拦截 + 施加亡魂 |
| `corrode` | `corrode_trait.gd` | 伤害前削甲 |
| `corrupt` | `corrupt_trait.gd` | 受伤计数 + 玩家回合末污染弃牌堆 |
| `whisper` | `whisper_trait.gd` | 玩家回合开始弃抽牌堆 |
| `damage_interaction` | `damage_interaction_trait.gd` | 施加弱点/抗力/免疫状态 + 生成标签 |

基类接口：

```gdscript
func setup(component, data: EnemyTraitData, params: Dictionary) -> void
func get_label() -> String                      # UI 标签
func on_battle_start() -> void
func on_turn_start(side: int) -> void
func on_turn_end(side: int) -> void
func on_damage_dealt(target_name: String, amount: int, final_amount: int, damage_type: String) -> void
func on_damage_taken(source: String, amount: int, final_amount: int, damage_type: String) -> void
func before_damage(target: Node, amount: int, damage_type: String) -> void
func try_prevent_death(source: String) -> bool
func wants_pre_battle_action() -> bool
```

---

## 4. 引擎介入点

| 文件 | 改动 |
|---|---|
| `CustomResources/enemy_data.gd` | + `traits: Array` |
| `CustomResources/enemy_trait_data.gd` | **新增** |
| `Core/Traits/enemy_trait_component.gd` | **新增** |
| `Core/Traits/enemy_trait_handler.gd` | **新增**（基类） |
| `Core/Traits/handlers/*.gd` | **新增** 7 个 |
| `Core/Effects/force_death_effect.gd` | **新增** |
| `Global/events.gd` | + `damage_incoming(source, target_node, amount, damage_type)` |
| `Global/battle_api.gd` | `deal_damage` / `player_take_damage_async` 在护甲吸收前 emit `damage_incoming` |
| `Core/Components/enemy_life_component.gd` | 死亡拦截 + `force_death()` + `is_dead()` 识别亡魂 + 禁止治疗 |
| `Core/Components/status_component.gd` | + `has_status()`；支持 `physical` 组绑定；回合开始后补 resolve 一次效果栈 |
| `Core/Effects/cleanse_effect.gd` | 跳过 `source_id` 以 `trait:` 开头的状态 |
| `Core/Combat/damage_types.gd` | `physical` 组显示名 + 组判断 |
| `Battle/enemy_controller.gd` | 暴露 `get_trait_component()`；`execute_action()` 不再需要额外死亡钩子（亡魂自行处理） |
| `Battle/battle_controller.gd` | `_spawn_enemies` 创建/setup 词条组件；`start_battle` 结算 `BATTLE_START` + 突袭；敌方回合末 emit `turn_ended(ENEMY)` |
| `Battle/enemy.tscn` | + `EnemyTraitComponent`、`EnemyTraitBar` |
| `Scenes/UI/enemy_trait_bar.gd` | **新增** |
| `Scenes/UI/status_bar_ui.gd` | 亡魂图标占位 |
| `addons/csv_tres/core/csv_schema.gd` | 新表 + `force_death` 别名 + `enemies.traits` JSON |
| `Design/Tables/enemies/enemies.csv` | + `traits` 列与分配 |
| `Design/Tables/enemy_traits/enemy_traits.csv` | **新增** |
| `Design/Tables/statuses/statuses.csv` | + `undying_spirit` |
| `Design/Tables/statuses/status_remove_effects.csv` | + `force_death` |
| `tests/test_enemy_traits.gd/.tscn` | **新增** |

### 关键时序

**战斗开始**

```text
start_battle()
  spawn enemies
  create EnemyTraitComponent per enemy
  hold effects / pre-battle statuses
  for each enemy: await trait_comp.on_battle_start()   # 弱点/抗力/免疫
  for each ambush enemy (action_order):
       await ctrl.plan_turn()        # 摸牌 + 规划
       await ctrl.execute_action()   # 行动
  turn_manager.start_player_turn()
```

**敌方回合结束**

```text
_start_enemy_turn_sequence()
  for each enemy: await ctrl.execute_action()
  Events.turn_ended.emit(ENEMY)      # 强韧在这里同步衰减
  turn_manager.start_player_turn()
```

**玩家回合结束**

```text
PlayerController: phase TURN_END → _cleanse_all_corruption()
TurnManager: Events.turn_ended.emit(PLAYER)
EnemyTraitComponent: corrupt handler 结算污染弃牌堆（净化之后）
```

**致命伤害（不死）**

```text
EnemyLifeComponent.take_damage()
  current_hp -= amount          # setter 钳到 0
  if current_hp <= 0:
      if has_status("undying_spirit"): return          # 亡魂期间不再判死
      if trait_comp.try_prevent_death(source):
          apply undying_spirit(duration=2)             # handler 内
          return
      _die(source)                                     # 正常死亡

亡魂 duration 1→0 时：
  StatusComponent.remove_status()
    → on_remove_effects: force_death
      → EnemyLifeComponent.force_death()
        → _die() → Events.enemy_died
```

**造成伤害（腐蚀）**

```text
BattleAPI.deal_damage / player_take_damage_async
  Events.damage_incoming.emit(source, target, amount, type)   # 同步
      → 来源敌人的 corrode handler: BattleAPI.strip_block(target, 2)
  正常护甲吸收 / 生命结算
```

---

## 5. UI

### 5.1 `EnemyTraitBar`

- `Scenes/UI/enemy_trait_bar.gd`，`extends Node2D`，挂在 `Enemy` 根节点下，**1:1 缩放**（与 `EnemyCardBar` 一致）。
- 位置：参考 `EnemyCardBar._reposition()`，放在牌条上方（`ui.position + Vector2(0, -half_h - 140)`）。
- 内容：单个 `Label`，如 `弱点 5 · 灼烧   突袭   腐蚀 2`；`tooltip_text` 为逐条描述。
- 更新：`enemy_trait_component.setup()` 后调用 `bar.show_traits(comp)`；敌人死亡时隐藏。
- 弱点/抗力/免疫的标签由 `damage_interaction` handler 生成：
  - `弱点 5 · 灼烧`
  - `抗力 3 · 毒素`
  - `免疫 · 物理`

### 5.2 不做的事（P1）

- 不做词条独立图标（`icon_path` 预留）。
- 不做词条详情弹窗（tooltip 足够）。
- 不把词条塞进 `StatusBarUI`（弱点/抗力/免疫的落地状态仍会正常显示图标）。

---

## 6. 兼容性与风险

| 风险 | 处理 |
|---|---|
| `turn_ended(ENEMY)` 是新增广播 | `BattleController._on_turn_ended` 只处理 PLAYER；`BattleLog` 会多记一条敌方回合结束（可接受） |
| 亡魂把 `is_dead()` 变复杂 | `is_dead()` 以「HP<=0 且无亡魂」为准；`force_death` 负责最终死亡；加测试覆盖 |
| 亡魂期间被治疗 | `EnemyLifeComponent.heal` 在 HP<=0 时返回 0 |
| 腐化 vs 回合末净化 | 延迟到净化之后结算，不改现有规则 |
| 突袭让玩家开局先挨打 | 只在指定敌人上启用；教学村民不加 |
| 腐蚀改变伤害数学 | 只在护甲吸收前削甲，不增加 HP 伤害 |
| `physical` 组绑定 | 只影响状态绑定层；伤害计算仍 normalize 成 slash，旧逻辑不变 |
| trait 状态被驱散 | `cleanse_effect` 跳过 `source_id` 以 `trait:` 开头的状态 |
| 词条与状态混淆 | 词条本身不进状态；只有弱点/抗力/免疫落地成状态 |
| 效果栈重入 | 腐蚀走同步 handler；强韧/腐化/低语直接改状态/牌堆，不经过效果栈 |

---

## 7. 测试计划

新增 `tests/test_enemy_traits.gd` + `.tscn`（合计 33）：

1. **数据**：9 个 `Data/EnemyTraits/*.tres` 可加载；4 个敌人的 `traits` 解析正确；所有引用的词条 id 存在。
2. **突袭**：带 `ambush` 的敌人，在玩家第 1 回合前完成一次摸牌 + 行动（临时 `BattleConfig` 装配战斗场景）。
3. **强韧**：敌人 `vulnerable ×3`，`turn_ended(ENEMY)` 后 `×2`；`decay_delay=1` 时本次不衰减。
4. **不死**：HP 3 受到 5 伤害 → HP 0、未死亡、获得亡魂；敌方回合结束/下一次回合开始后亡魂消散 → 死亡并广播一次。
5. **腐蚀**：玩家护甲 5，来源敌人造成伤害 → 护甲先 -2，再正常吸收。
6. **腐化**：敌人受伤后，玩家回合结束（净化后）弃牌堆中有 1 张 `corrupted`；同回合最多 1 张。
7. **低语**：玩家抽牌堆 5 张，`turn_started(PLAYER)` 后 4 张、弃牌堆 +1，`reason="whisper"`。
8. **弱点/抗力/免疫**：
   - 灼烧弱点 5：灼烧伤害 +5；
   - 毒素抗力 3：毒素伤害 -3（最低 0）；
   - 物理免疫：挥砍/穿刺/钝击 = 0，灼烧正常。
9. **CSV**：`import all --dry` 新增 9 条词条 + 1 条状态，0 差异；`test_csv_roundtrip` 自动覆盖新表。

---

## 8. 实施顺序

1. 数据层：`EnemyTraitData`、`enemy_traits.csv`、`enemies.csv` traits 列、`undying_spirit` 状态、schema、生成 `.tres`。
2. 运行时：`EnemyTraitComponent` + handler 基类 + 7 个 handler + `force_death` 效果。
3. 引擎接入：死亡判定、回合事件、伤害前信号、physical 组、cleanse 跳过。
4. UI：`EnemyTraitBar` + 亡魂图标占位。
5. 词条分配 + 数值落表。
6. 测试 + 全量回归（33/33 + CSV 0 差异）。

---

## 9. 待确认

1. **Boss 的免疫**：示例里是「免疫 物理」。但玩家初始牌组几乎全是物理（挥砍）伤害，Boss 免疫物理会让当前 Demo 的 Boss 战几乎无法取胜。后续配置时建议先用 **`免疫 心灵`**，把「免疫 物理」留给需要元素解的精英怪。
2. **亡魂的显示**：HP 显示为 0 + 状态栏出现「亡魂」图标，是否能接受？（另一种是 UI 显示 1 HP，但内部仍是 0。）
3. **首批分配**：本轮不落表（按你的要求），等机制验收后再单独做数值分配。

---

## 10. 一句话

> 词条是敌人的永久被动标签；突袭/不死/腐蚀/腐化/低语/强韧由 handler 精确介入时序，弱点/抗力/免疫是带参数的词条实例并落地成 1.7 的通用状态；所有数据只改 CSV。

---

## 11. 实施记录（2026-11-17）

### 验证结果

```text
测试：33 / 33 ALL PASS（新增 test_enemy_traits）
CSV：enemy_traits 9 / statuses 15
     import all --dry：全部 0 新增 / 0 修改 / 0 删除
现有敌人：villager / deep_one / fanatic_priest / boss_tentacle 的 traits 均为 []
```

### 新增文件

| 文件 | 说明 |
|---|---|
| `CustomResources/enemy_trait_data.gd` | 词条定义 Resource |
| `Core/Traits/enemy_trait_component.gd` | 词条运行时组件 |
| `Core/Traits/enemy_trait_handler.gd` | handler 基类 |
| `Core/Traits/handlers/ambush_trait.gd` | 突袭 |
| `Core/Traits/handlers/tough_trait.gd` | 强韧 |
| `Core/Traits/handlers/undying_trait.gd` | 不死 |
| `Core/Traits/handlers/corrode_trait.gd` | 腐蚀 |
| `Core/Traits/handlers/corrupt_trait.gd` | 腐化 |
| `Core/Traits/handlers/whisper_trait.gd` | 低语 |
| `Core/Traits/handlers/damage_interaction_trait.gd` | 弱点 / 抗力 / 免疫 |
| `Core/Effects/force_death_effect.gd` | 强制死亡（亡魂消散） |
| `Scenes/UI/enemy_trait_bar.gd` | 敌人头顶词条标签 |
| `Design/Tables/enemy_traits/enemy_traits.csv` | 9 个词条定义 |
| `Data/EnemyTraits/*.tres` | 生成的词条资源 |
| `Data/Statuses/undying_spirit.tres` | 亡魂状态 |
| `Generated/enemy_trait_registry.gd` | 词条注册表 |
| `tests/test_enemy_traits.gd/.tscn` | 回归测试（含突袭集成） |

### 修改文件

- `CustomResources/enemy_data.gd`：+ `traits: Array`
- `Design/Tables/enemies/enemies.csv`：+ `traits` 列（全部 `[]`）
- `Design/Tables/statuses/statuses.csv`：+ `undying_spirit`
- `Design/Tables/statuses/status_remove_effects.csv`：+ `force_death`
- `Core/Status/status_component.gd`：`has_status` / `notify_changed` / `physical` 组 / 回合开始后补 resolve
- `Core/Combat/damage_types.gd`：`physical` 组显示名
- `Core/Components/enemy_life_component.gd`：亡魂拦截 / `force_death` / 禁止治疗
- `Core/Effects/cleanse_effect.gd`：跳过 `trait:` 来源状态
- `Global/events.gd`：+ `damage_incoming`
- `Global/battle_api.gd`：护甲吸收前广播 `damage_incoming`
- `Battle/battle_controller.gd`：词条组件装配 / 战斗开始结算 / 突袭 / 敌方回合末 `turn_ended(ENEMY)`
- `Battle/enemy_controller.gd`：`get_trait_component()`
- `Battle/enemy.tscn`：+ `EnemyTraitComponent`、`EnemyTraitBar`
- `Scenes/UI/status_bar_ui.gd`：亡魂图标占位
- `addons/csv_tres/core/csv_schema.gd`：新表 + `force_death` 别名 + `enemies.traits` JSON
- `addons/csv_tres/core/csv_importer.gd`：空 JSON → 数组字段时返回 `[]`

### 关键实现细节

1. **handler-only**：9 个词条全部由 handler 实现，没有通用钩子表；避免了效果栈时序问题。
2. **亡魂**：`undying` handler 在致命时把 HP 归 0 并施加 `undying_spirit`；`EnemyLifeComponent.is_dead()` 在亡魂存在时返回 false；亡魂消散通过 `on_remove_effects: force_death` 真正死亡。持续时间按致命发生的侧别动态取 2（玩家回合）/ 1（敌方回合）。
3. **突袭**：`BattleController._run_ambush_actions()` 在玩家第 1 回合前串行调用 `plan_turn()` + `execute_action()`；测试验证了「玩家回合前已获得护甲」。
4. **腐蚀**：走 `Events.damage_incoming` 同步窗口 + `BattleAPI.strip_block()`，保证在护甲吸收前。
5. **腐化**：延迟到 `turn_ended(PLAYER)`（净化之后）污染弃牌堆，不改现有净化规则。
6. **physical 组**：状态绑定层保留 `physical` 标记；`get_status_value` 命中所有物理类型；伤害计算仍按旧规则 normalize。
7. **cleanse**：跳过 `source_id` 以 `trait:` 开头的状态，词条弱点不可被净化。
8. **强韧与词条弱点**：强韧同样跳过 `trait:` 来源的状态，避免怪物自己的「弱点击」词条被自己的强韧逐回合衰减。
9. **UI 占位**：亡魂暂时使用 `berserk.png` 图标；`EnemyTraitBar` 显示词条名与 tooltip 描述。

### 后续配置示例

机制已就绪，后续只需在 `enemies.csv` 的 `traits` 列填 JSON（本轮故意留空）：

```csv
deep_one,...,"[""ambush"",{""id"":""corrode"",""amount"":2}]",...
boss_tentacle,...,"[""undying"",{""id"":""corrupt"",""max_per_turn"":1},{""id"":""immunity"",""damage_type"":""physical""}]",...
```

> 填完后 `import all --dry` 应显示对应敌人「修改 N」，再 `import all` 生成 `.tres`。
