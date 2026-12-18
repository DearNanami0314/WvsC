# Demo 1.8-P4 — 奖励系统（设计稿）

> **状态**：已实施（2026-11-17）
> **基线**：1.8-P3（35/35 测试）
> **范围**：固定卡牌、卡牌/技能掉落（固定/类型随机/全局随机）、金币、BUFF、塔罗牌驱动的奖励档案、奖励界面
> **非目标**：遗物系统、商店改版、塔罗流程重做

---

## 0. 现状

- 胜利后 `RunManager._grant_battle_rewards()` **静默发放**：
  - 金币：`BattleNode.rewards_gold` 或 `BattleConfig.gold_reward_min/max`
  - 固定卡：`BattleNode.rewards_cards`
  - 随机 1 张卡：`BattleNode.rewards_random_card_pool`
- **没有奖励界面**，玩家只在结算面板看到统计。
- `BattleConfig.card_reward_pool` / `drops_relic` 未使用。
- 塔罗牌与奖励没有任何数据关联。
- 技能、BUFF 不能作为奖励。
- BUFF 没有“持续 N 场战斗”的持久系统。

---

## 1. 目标模型

一场战斗胜利后，奖励由三部分叠成：

```text
最终奖励
  ├─ 塔罗牌档案（Tarot Reward Profile）
  │    - 决定“必出什么类别”：恶魔必出卡、死神必出 BUFF+卡、世界必出技能
  │    - 可含固定条目 / 类型随机 / 全局随机
  ├─ 怪物掉落（Enemy Reward）
  │    - 怪物种类决定“类型随机”的池
  │    - 具体怪物个体可覆盖类型池，或提供固定掉落
  └─ 基础金币（BattleConfig / BattleNode）
```

### 四类奖励

| 类别 | 数据形态 | 进入位置 |
|---|---|---|
| 固定卡牌（任务道具/药水） | `CardData` id | 玩家抽牌堆 |
| 卡牌 | `CardData` id（池选） | 玩家抽牌堆 |
| 技能 | `Skill` id（池选） | 替换对应技能槽 |
| 金币 | 数值 | `CharacterStats.gold` |
| BUFF | `BattleBuffData` | `CharacterStats.active_buffs`，持续 N 场 |

### 三种掉落方式

| mode | 含义 |
|---|---|
| `fixed` | 指定具体 id（卡/技能/BUFF） |
| `type_random` | 从“怪物种类”对应的池随机 |
| `global_random` | 从全局池随机 |

---

## 2. 数据模型

### 2.1 `RewardEntryData`

`CustomResources/reward_entry_data.gd`

```gdscript
class_name RewardEntryData
extends Resource

enum Kind { GOLD, CARD, SKILL, BUFF }
enum Mode { FIXED, TYPE_RANDOM, GLOBAL_RANDOM }

@export var kind: Kind = Kind.CARD
@export var mode: Mode = Mode.TYPE_RANDOM
## FIXED：具体卡/技能/BUFF id
@export var ref_id: String = ""
## TYPE_RANDOM / GLOBAL_RANDOM：池 id（留空时按 kind + 怪物种类推导）
@export var pool_id: String = ""
## 生成几个候选（0 = 直接发放，不做选择）
@export var choice_count: int = 0
## 最终获得几个（choice_count > 0 时通常为 1）
@export var pick_count: int = 1
## 金币专用
@export var gold_min: int = 0
@export var gold_max: int = 0
## 可选：是否允许跳过
@export var skippable: bool = true
```

### 2.2 `RewardProfileData`

`CustomResources/reward_profile_data.gd`

```gdscript
class_name RewardProfileData
extends Resource

@export var id: String = ""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var entries: Array[RewardEntryData] = []
```

### 2.3 `RewardPoolData`

`CustomResources/reward_pool_data.gd`

```gdscript
class_name RewardPoolData
extends Resource

enum Kind { CARD, SKILL, BUFF }

@export var id: String = ""
@export var kind: Kind = Kind.CARD
## 包含标签（空 = 不限）；例如 potion|quest 用于固定卡池
@export var include_tags: PackedStringArray = PackedStringArray()
## 排除标签
@export var exclude_tags: PackedStringArray = PackedStringArray()
## 稀有度权重：Common:50|Uncommon:35|Rare:13|Legendary:2
@export var rarity_weights: String = ""
## 是否包含普通牌 A~10
@export var include_normal: bool = false
## 显式 id 列表（非空时只用这些）
@export var explicit_ids: PackedStringArray = PackedStringArray()
```

- 池是**卡/技能/BUFF 的筛选器 + 权重**，不复制内容。
- 类型随机默认按 `<enemy.type>_<kind>` 找池，例如 `cultist_cards`；找不到回退 `global_cards`。

### 2.4 `BattleBuffData`

`CustomResources/battle_buff_data.gd`

```gdscript
class_name BattleBuffData
extends Resource

@export var id: String = ""
@export var buff_name: String = ""
@export_multiline var description: String = ""
@export var icon_path: String = ""
## 持续几场战斗
@export var duration_battles: int = 1
## 每场战斗开始时施加的状态：[{"status_id":"strength","stacks":1}, ...]
@export var pre_battle_statuses: Array = []
## 持续期间修改的角色属性：{"cards_per_turn":1,"max_hand_size":1}
@export var modifiers: Dictionary = {}
```

- `CharacterStats.active_buffs: Array[Dictionary]`，元素 `{id, remaining_battles}`。
- 获得时立即应用 `modifiers`；每场战斗开始应用 `pre_battle_statuses`；战斗结束 `remaining_battles -= 1`，到 0 移除 `modifiers`。
- 存档保存 `active_buffs`。

### 2.5 关联字段

- `TarotCard.reward_profile: RewardProfileData`（CSV 新增 `reward_profile` 引用列）。
- `EnemyData.type: String`（种类：`humanoid` / `deep_one` / `cultist` / `eldritch`）。
- `EnemyData.reward_pool: String`（可选，具体个体覆盖类型池）。
- `BattleConfig.reward_profile` 可选覆盖（事件战/测试用）。

---

## 3. 掉落合成规则

```text
build_bundle(battle_node, tarot_card, enemies, rng):
  profile = tarot_card.reward_profile
            或 battle_config.reward_profile
            或 default_profile_by_battle_type
  for entry in profile.entries:
      if kind == GOLD: 金币 = 战斗基础金币 + entry 的 gold_min..max
      if mode == FIXED: 直接加入 ref_id
      if mode == TYPE_RANDOM:
          pools = 所有敌人的 enemy.reward_pool 或 <type>_<kind>（去重）
          合并各池候选；每个候选使用其来源池的 rarity_weights
          同一候选出现在多个池时取最高权重
          从合并结果按候选权重抽 choice_count 个
      if mode == GLOBAL_RANDOM:
          pool = global_<kind>
          抽 choice_count 个候选
```

- **固定掉落**：直接发放，不需要选择。
- **类型随机**：候选池来自怪物种类/个体；多敌人时取**所有敌人类型池的并集**（`enemies[0]` 只是单敌人/Boss 战的常见情况）。并集去重，权重**不共用**：每个候选按提供它的池的 `rarity_weights` 计算，重复候选取最高权重，避免同一张牌因出现在多个池而被重复计权。
- **全局随机**：全局池。
- **塔罗档案**决定“必出类别”，不强制具体内容；具体内容由怪物池决定。这样“恶魔必出卡”可以是“从该恶魔的类型池里三选一”。
- 战斗基础金币仍来自 `BattleConfig.gold_reward_min/max` / `BattleNode.rewards_gold`；档案可以加额外金币条目。

### 塔罗档案示例

```text
devil_battle:
  - CARD / TYPE_RANDOM / choice 3 / pick 1
  - GOLD / FIXED / +0

death_battle:
  - BUFF / TYPE_RANDOM / choice 3 / pick 1
  - CARD / TYPE_RANDOM / choice 3 / pick 1

world_battle:
  - SKILL / TYPE_RANDOM / choice 3 / pick 1
  - GOLD / FIXED / +20
```

---

## 4. 奖励流程

```text
战斗胜利
  → BattleController 收集：BattleNode、当前塔罗牌、敌人、角色状态
  → RewardService.build_bundle(...)
  → 显示 RewardScreen
       ├─ 金币（自动）
       ├─ 固定卡/固定技能/固定 BUFF（自动展示）
       ├─ 卡牌三选一
       ├─ 技能三选一
       └─ BUFF 三选一
  → 玩家选择 / 跳过
  → RewardService.grant(bundle, selections)
       ├─ 金币
       ├─ CardInstance → draw_pile
       ├─ Skill → 替换对应槽位（或让玩家选槽位）
       └─ BUFF → active_buffs
  → 保存
  → RunManager.on_battle_resolved() → 返回探索
```

### 兼容

- `BattleNode.rewards_gold/rewards_cards/rewards_random_card_pool` 保留为**无档案时的回退**。
- `RunManager._grant_battle_rewards` 改为调用 `RewardService`（或只在无奖励界面时使用），避免双发。
- 失败战斗不进入奖励流程。

---

## 5. 技能奖励与槽位

- 玩家有 10 个固定槽位（6 牌型 + 4 花色）。
- 技能奖励默认**替换该技能自己的槽位**（与商店一致），奖励界面明确显示：
  ```text
  获得「元素调和」→ 替换 PAIR 槽位（当前：回春）
  ```
- 可选：让玩家在多个技能中选择，再确认替换。
- 如果技能 `slot` 为空，不能作为奖励（与商店一致）。

---

## 6. BUFF 系统

- 获得 BUFF：加入 `CharacterStats.active_buffs`，`remaining_battles = duration_battles`。
- 立即应用 `modifiers`（例如 +1 每回合抽牌、+1 手牌上限）。
- 每场战斗开始：施加 `pre_battle_statuses`（例如 +1 力量、+1 荆棘）。
- 每场战斗结束：`remaining_battles -= 1`；到 0 时移除 `modifiers`，从列表删除。
- 存档：`CharacterStats.export_save/load_from_save` 保存 `active_buffs`。
- UI：情况面板 / 角色 HUD 显示当前 BUFF 和剩余场数；奖励界面显示描述与持续场数。

示例 BUFF：

| id | 效果 | 持续 |
|---|---|---|
| `blessing_of_flame` | 每场开始 +1 力量 | 3 场 |
| `quick_study` | 持续期间每回合多抽 1 张 | 2 场 |
| `iron_oath` | 每场开始 +3 护甲 | 1 场 |

---

## 7. CSV

### 7.1 新增表

- `rewards/reward_profiles.csv`
  `id,display_name,description`
- `rewards/reward_entries.csv`
  `profile_id,order,kind,mode,ref_id,pool_id,choice_count,pick_count,gold_min,gold_max,skippable`
- `rewards/reward_pools.csv`
  `id,kind,include_tags,exclude_tags,rarity_weights,include_normal,explicit_ids`
- `rewards/buffs.csv`
  `id,buff_name,description,icon_path,duration_battles,pre_battle_statuses,modifiers`
  - `pre_battle_statuses` / `modifiers` 用 JSON 列。

### 7.2 关联列

- `tarot/<stage>/cards.csv` + `tarot/hidden/cards.csv` 增加 `reward_profile`（引用 `Data/Rewards/Profiles/`）。
- `enemies/enemies.csv` 增加 `type` / `reward_pool`。
- `battles/battles.csv` 可选增加 `reward_profile` 覆盖。

### 7.3 Schema

- 新表 `reward_profiles` / `reward_entries`（child）/ `reward_pools` / `buffs`。
- `tarot_card.gd` 增加 `reward_profile` 引用。
- `enemy_data.gd` 增加 `type` / `reward_pool`。
- `battle_config.gd` 可选 `reward_profile`。
- 注册表：`Data/Rewards/Profiles/`、`Data/Rewards/Pools/`、`Data/Rewards/Buffs/`。

---

## 8. 奖励界面

建议新场景 `Scenes/Battle/reward_screen.tscn`：

- 顶部：胜利 + 金币。
- 固定奖励：卡/BUFF/技能图标 + 文本。
- 选择区：
  - 卡牌三选一（复用 `CardUI`）
  - 技能三选一（名字 + 描述 + 替换槽位）
  - BUFF 三选一（名字 + 描述 + 持续场数）
- 按钮：`确认` / `跳过`（可选条目）。
- 确认后发放奖励并返回探索。

> 也可以扩展现有 `VictoryScreen`，但奖励选择（卡面/技能/ BUFF）内容较多，独立 `RewardScreen` 更清晰。

---

## 9. 测试计划

新增 `test_rewards` / `test_battle_buffs`：

1. 数据/注册表：档案、条目、池、BUFF 加载。
2. `devil_battle`：必出卡牌三选一；`death_battle`：BUFF + 卡；`world_battle`：技能。
3. 三种 mode：fixed / type_random / global_random。
4. 池权重/稀有度/标签过滤。
5. 技能奖励替换槽位。
6. 金币叠加（基础 + 档案）。
7. BUFF：获得、战斗开始施加状态、战斗结束递减、到期移除 modifiers、存档往返。
8. 无档案回退到旧的 `BattleNode` 奖励。
9. CSV `import all --dry` 0 差异；`test_csv_roundtrip`。

---

## 10. 实施顺序

1. 数据层：4 张奖励表 + 关联列 + schema + 生成。
2. `RewardService`：构建 bundle / 选池 / 发放 / 存档。
3. `BattleBuff` 系统：CharacterStats + 战斗开始/结束 + 存档。
4. 奖励流程接入：BattleController → RewardScreen → grant → RunManager。
5. UI：奖励界面 / 技能槽位确认 / 跳过。
6. 内容：恶魔/死神/世界档案 + 敌人池 + 示例 BUFF。
7. 测试 + 全量回归。

---

## 11. 已确认决策（2026-11-17）

1. 随机掉落：**三选一，可跳过**；固定掉落自动发放。
2. 怪物分类：先用 `EnemyData.type` 占位（humanoid / deep_one / cultist / eldritch）；后续可能迁移到词条。
3. 多敌人战斗：**所有敌人的类型池并集**。
4. 技能奖励：技能有固定槽位（如魔法飞弹只进顺子槽），直接替换该槽位。
5. BUFF：以**开场效果**为主——每场战斗开始施加 `pre_battle_statuses`，持续 N 场。
6. 固定卡（任务/药水）：机制支持 fixed 条目与标签过滤；正式药水卡内容后续加。
7. 奖励界面：独立 `RewardScreen`。

---

## 12. 实施记录（2026-11-17）

### 验证

```text
测试：36 / 36 ALL PASS（新增 test_rewards）
CSV：reward_profiles 3 / reward_pools 10 / battle_buffs 3
     import all --dry：全部 0 新增 / 0 修改 / 0 删除
```

### 新增文件

| 文件 | 说明 |
|---|---|
| `CustomResources/reward_entry_data.gd` | 奖励条目 |
| `CustomResources/reward_profile_data.gd` | 奖励档案 |
| `CustomResources/reward_pool_data.gd` | 奖励池 |
| `CustomResources/battle_buff_data.gd` | 持续场数 BUFF |
| `Core/Rewards/reward_service.gd` | 构建/抽取/发放 |
| `Scenes/Battle/reward_screen.gd/.tscn` | 奖励界面 |
| `Design/Tables/rewards/reward_profiles.csv` | 恶魔/死神/世界档案 |
| `Design/Tables/rewards/reward_entries.csv` | 档案条目（三选一） |
| `Design/Tables/rewards/reward_pools.csv` | 类型/全局池 |
| `Design/Tables/rewards/buffs.csv` | 3 个 BUFF |
| `Data/Rewards/...` | 生成资源 |
| `Generated/reward_profile_registry.gd` 等 | 注册表 |
| `tests/test_rewards.gd/.tscn` | 回归测试 |

### 修改文件

- `CustomResources/tarot_card.gd`：+ `reward_profile`
- `CustomResources/enemy_data.gd`：+ `type` / `reward_pool`
- `Core/Character/character_stats.gd`：+ `active_buffs`、获得/递减/存档、BUFF 修改器
- `Battle/battle_controller.gd`：胜利 → RewardScreen；BUFF 开场状态；战后递减
- `Global/run_manager.gd`：`on_battle_resolved(..., rewards_already_granted)`，避免双发
- `Scenes/UI/situation_panel.gd`：显示持续 BUFF 与剩余场数
- `addons/csv_tres/core/csv_schema.gd`：3 张奖励表 + 关联列 + 注册表
- tarot cards CSV：恶魔/死神/世界/隐藏死神绑定档案
- `enemies.csv`：type 占位

### 当前档案

| 塔罗 | 档案 | 必出 |
|---|---|---|
| 恶魔 `stage1_devil` | `devil_battle` | 卡牌三选一 |
| 死神 `stage1_death` | `death_battle` | BUFF 三选一 + 卡牌三选一 |
| 世界 `stage1_world` | `world_battle` | 技能三选一 |
| 隐藏死神 `stage1_death_1` | `death_battle` | 同死神 |

### 当前 BUFF

| id | 效果 | 持续 |
|---|---|---|
| `flame_blessing` | 开场 +1 力量 | 3 场 |
| `iron_oath` | 开场 +1 阿瓦隆庇护 | 2 场 |
| `quick_study` | 开场 +1 活力 | 2 场 |

### 说明

- 技能奖励按技能自身槽位替换（与商店一致）。
- 奖励界面目前是文字按钮版（卡名/技能名/BUFF 名），卡面预览可后续替换成 `CardUI`。
- 固定卡（任务/药水）尚未加具体卡牌内容；`fixed` 条目与标签过滤已就绪。
- 怪物分类 `type` 是临时属性；后续如果迁到词条，只需改 `RewardService._resolve_pool_ids` 的读取来源。
- 商店尚未排除 `quest/potion` 标签；加入固定卡内容时需要同步。
