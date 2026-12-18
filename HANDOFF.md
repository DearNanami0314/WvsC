# WvsC 项目现状与交接

> 更新时间：2026-12-18  
> 当前阶段：Demo 1.10（缝皮人 / 纺锤体 / 缢母与召唤物、维持状态、莫比乌斯、进化、强制出牌 + 审计修复）  
> 重要状态：**1.8 / 1.9 / 1.10 的改动基本都还没有提交**。`git log -1` 仍是 `e9b2d2e`，工作区有大量 modified / deleted / untracked 文件。  
> **不要执行 `git reset`、`git checkout -- .`、`git stash` 或批量删除 `.uid`**，当前工作区就是唯一最新版本。

---

## 0. 先读什么

按顺序读：

1. 本文件：项目边界、现状、坑、下一步。
2. `开发文档/CSV配置工具-速查卡.md`：改内容必须知道的表结构、命令和效果别名。
3. `开发文档/WvsC_已实装内容盘点_状态技能词条.pdf`：当前状态 / 技能 / 词条的全量清单。
4. `开发文档/策划设计手册-现有内容与可实现效果.md`：框架能力地图和设计配方。**注意：它的数量统计已经落后于 CSV**，详见第 8 节。
5. `开发文档/Demo1.8-P1~P4`：词条、卡牌状态、共享时间轴、奖励系统的设计说明。

---

## 1. 30 秒速览

WvsC 是一个 Godot 4.7.2 的 2D 卡牌肉鸽：

- 用塔罗牌选择探索节点。
- 战斗使用扑克牌牌型：单张 / 对子 / 三条 / 顺子 / 同花 / 葫芦 / 四条。
- 玩家和怪物都有技能槽位、状态、时间轴和词条。
- 主循环：

```text
主菜单
→ 选塔罗 / 揭示节点
→ 叙事 / 选择 / 战斗 / 商店 / 抽卡判定 / 结算
→ 战斗奖励（卡牌 / 技能 / 金币 / BUFF）
→ 下一个节点
→ 章节结算 → 下一幕
```

当前可直接跑的完整内容：

- 66 张卡牌、42 个玩家技能、35 个敌方技能。
- 19 个战斗状态、9 个卡牌状态、3 个长期增益。
- 18 个敌人词条、14 只敌人、8 场战斗。
- 17 个环境、2 个随从、13 条百科。
- 24 张塔罗、21 个探索节点。
- 3 个奖励档案、10 个奖励池、1 个商店。

验证基线（2026-12-18）：

- 全量 headless 测试：**60/60 通过**，退出码全 0。
- 普通 CSV：**20 张表，0 新增 / 0 修改 / 0 删除**（`test_csv_sync` 也会只读校验）。
- 节点 CSV：**21 个节点，0 写入 / 0 orphan**。
- 内容盘点 PDF：15 页（仍是 1.8 口径，1.10 新增内容以 CSV 为准）。

---

## 2. 环境与常用命令

Godot 可执行文件：

```text
D:\En\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe
```

项目根目录：

```text
D:\Creation\WvsC
```

### 2.1 运行游戏

```powershell
& "D:\En\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe" --path "D:\Creation\WvsC"
```

主场景：`res://Scenes/UI/main_menu.tscn`

### 2.2 单测

```powershell
& "D:\En\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe" `
  --headless --path "D:\Creation\WvsC" --quit-after 3000 `
  "res://tests/test_node_csv.tscn"
```

测试成功标志：日志出现 `ALL PASS`，进程退出码 0。

### 2.3 普通 CSV 导入

```powershell
$GD = "D:\En\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"

& $GD --headless --path "D:\Creation\WvsC" --quit-after 3000 `
  "res://tools/csv_cli.tscn" -- import all --dry

& $GD --headless --path "D:\Creation\WvsC" --quit-after 3000 `
  "res://tools/csv_cli.tscn" -- import all
```

规则：

- 先 `--dry` 看条数。
- 正常时输出 `新增 0 / 修改 N / 未变 X / 删除 0`。
- 不要带 `--apply`，普通 CSV 的 `import` 会直接写入 `.tres` 和 `Generated/*_registry.gd`。

### 2.4 节点 CSV

```powershell
$GD = "D:\En\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"

# 节点 .tres -> 分类型 CSV（会写 Design/Tables/tarot/<stage>/<type>_nodes.csv）
& $GD --headless --path "D:\Creation\WvsC" --quit-after 3000 `
  "res://tools/node_csv_cli.tscn" -- export

# 节点 CSV -> nodes/<type>/*.tres；默认 dry-run
& $GD --headless --path "D:\Creation\WvsC" --quit-after 3000 `
  "res://tools/node_csv_cli.tscn" -- import

# 真正写入，并自动重建 Generated/node_index.gd
& $GD --headless --path "D:\Creation\WvsC" --quit-after 3000 `
  "res://tools/node_csv_cli.tscn" -- import --apply
```

正常 dry-run 日志：

```text
[node_csv] import ok=true nodes=21 written=0 orphans=0
```

### 2.5 只重建节点索引

```powershell
& $GD --headless --path "D:\Creation\WvsC" --quit-after 3000 `
  "res://tools/node_index_cli.tscn"
```

---

## 3. 目录与数据流

```text
Core/                 系统逻辑：效果、状态、词条、判定、详情、节点、奖励、随从
Battle/               战斗控制器、敌人、玩家、随从
Scenes/               UI / 战斗 / 探索 / 塔罗抽牌
CustomResources/      Resource 数据类
Global/               Events、RunManager、BattleAPI、LogManager
Design/Tables/        CSV 唯一数据源
Data/                 由 CSV 生成的 .tres
Generated/            由工具生成的注册表
tests/                headless 测试场景
tools/                csv_cli / node_csv_cli / node_index_cli
```

标准数据流：

```text
Design/Tables/**/*.csv
  ├─ tools/csv_cli
  │    ├─ Data/**/*.tres
  │    └─ Generated/*_registry.gd
  │
  └─ tools/node_csv_cli
       ├─ Data/Tarot/<stage>/nodes/<type>/*.tres
       └─ Generated/node_index.gd
```

硬规则：

- **改内容只改 CSV**。
- **不要手改 `Data/` 和 `Generated/`**，下次导入会覆盖。
- `Design/.gdignore` 不能删。
- CSV 用 UTF-8；当前大量文件是 BOM + CRLF。
- 引用填 id，不填路径；列表用 `|`；JSON 用双引号、不能换行、不能有尾逗号。
- Godot 4.7 生成的 `.uid` 文件虽然现在是 untracked，但不要批量删除。

---

## 4. 已实现系统

### 4.1 战斗与伤害

入口：

- `Global/battle_api.gd`
- `Battle/battle_controller.gd`
- `Core/Combat/damage_types.gd`
- `Core/Components/enemy_life_component.gd`

伤害管线：

```text
基础伤害
+ 力量
+ 弱点（指定伤害类型）
- 抗力（指定伤害类型）
- 固定减伤（阿瓦隆庇护 / 厚皮）
→ 免疫则 0
→ 护甲
→ ×易伤
→ 环境修正
```

DoT 不吃力量 / 易伤 / 固定减伤，但仍吃弱点 / 抗力 / 免疫。

已支持伤害类型：

`slash` / `pierce` / `blunt` / `burn` / `freeze` / `poison` / `force` / `psychic` / `radiant` / `necrotic`

### 4.2 战斗状态

数据：

- `Design/Tables/statuses/statuses.csv`
- 触发器 / 施加 / 移除效果子表

当前 19 个：

`阿瓦隆庇护`、`狂暴`、`闪避`、`虚损`、`中毒`、`压力`、`力量`、`抑制`、`荆棘`、`活力`、`易伤`、`弱点`、`抗力`、`免疫`、`亡魂`、`束缚`、`受伤`、`抽离`、`吸取`

`抽离` / `吸取` 为关联/维持状态（`is_maintained` / `linked_status_id`），维持者受到单次伤害达到其生命约 10% 或触发强力控制时打断；层数缩放触发支持 `scale_with_stacks=false`，`status_stacks` 可作为条件/公式变量。

关键机制：

- `CharacterStats` 持有状态层数。
- 周期 / 反应触发由 `StatusComponent` 处理。
- 弱点 / 抗力 / 免疫是三个通用状态，按 `damage_type_id` 参数化；同类弱点 / 抗力取最高，免疫唯一。
- `wounded`：打出非单张牌型时，每层额外削减护盾。
- `bound`：打出技能或受攻击时额外弃手牌；层数主要增加持续时间。
- `undying_spirit`：生命归零后仍可行动，消散时死亡。

### 4.3 卡牌状态

数据：

- `Design/Tables/card_statuses/card_statuses.csv`
- `card_status_triggers.csv`
- `card_status_trigger_effects.csv`

当前 9 个：

`污染`、`封印`、`刺痛`、`脆弱`、`祝福`、`滋养`、`洞见`、`封锁`、`缝合`

实现：

- `Core/Cards/card_status_data.gd`
- `Core/Cards/card_status_instance.gd`
- `Core/Cards/card_status_service.gd`
- `Core/Cards/card_status_effect_util.gd`

语义：

- 附着在单张牌上，跟随牌移动 / 弃置。
- 持续时间：`until_discard` / `until_turn_end`。
- 支持无法打出、打出时自伤、持有时施加易伤、打出时获得护甲 / 回收 / 摸牌、额外弃牌。
- 卡牌状态不是战斗状态，注册表是独立的 `CardStatusRegistry`。

### 4.4 敌人词条

数据：

- `Design/Tables/enemy_traits/enemy_traits.csv`

实现：

- `Core/Traits/enemy_trait_component.gd`
- `Core/Traits/enemy_trait_handler.gd`
- `Core/Traits/handlers/*.gd`

当前 18 个：

`突袭`、`强韧`、`不死`、`腐蚀`、`腐化`、`低语`、`弱点`、`抗力`、`免疫`、`混沌因子`、`命线收束`、`丝腺`、`厚皮`、`灵巧`、`撕裂`、`连结`、`伴生`、`莫比乌斯`

- `弱点 / 抗力 / 免疫` 已改为被动词条（`damage_interaction_trait.gd` 提供 `get_damage_interaction`），由 `EnemyTraitComponent.modify_damage_interaction` 接入伤害结算，不再往状态栏施加状态。
- `莫比乌斯`：每场首次 HP 降到 50% 及以下（含致命伤害）立即回满。

要点：

- 词条是怪物配置，不是状态；有开局、被动、受击、时间轴、牌堆规则等类型。
- `弱点 / 抗力 / 免疫` 是参数化词条，词条本身负责开局施加对应状态。
- `命线收束` 把怪物牌堆改为纯偶数：2/4/6/8/10/Q。
- `丝腺` 让施加束缚时额外 +1 层。
- `厚皮` 通过 `EnemyTraitHandler.modify_incoming_damage()` 和 `BattleAPI` 接入，参数 `amount` 默认 1；护盾前生效。
- `混沌因子` 接管时间轴，非单张敌方行动推动 Token。

### 4.5 共享时间轴

- `Core/Combat/time_axis.gd`
- `Scenes/Battle/global_time_bar_ui.gd`
- `EnemySkill` / `EnemyData` 的时间轴字段

规则：

- 时间轴固定长度 12。
- 所有敌人共享一条轴。
- 敌方非单张技能推进 Token；单张不推进。
- 一轮结束时整体 -1。
- 到达终点立即执行时间轴技能。
- 支持二阶段时间轴增长。
- `chaos_factor` 词条可接管推进逻辑。

### 4.6 玩家技能与卡牌

数据：

- `Design/Tables/skills/skills.csv`
- `Design/Tables/skills/skill_effects.csv`
- `Design/Tables/cards/cards.csv`
- `Design/Tables/cards/card_special*.csv`

当前：

- 42 个玩家技能。
- 7 个默认牌型技能 + 7 个梅林专属 + 28 个通用。
- 66 张卡牌。
- 26 个特殊卡牌效果。

效果系统：

- `skill_effects.csv` 用 `parent` + `slot` 表达条件 / 循环嵌套。
- `effect` 列是效果别名，完整列表见 `CSV配置工具-速查卡.md`。
- 常用：`damage`、`block`、`draw`、`apply_status`、`cleanse`、`transform_card`、`conditional`、`repeat_until`、`set_var`、`discard`、`enemy_discard`、`set_flag`。
- 新效果脚本加到 `Core/Effects/`，同时在 `addons/csv_tres/core/csv_schema.gd` 注册别名。

### 4.7 奖励 / 商店 / 长期增益

实现：

- `Core/Rewards/`
- `Scenes/Battle/reward_screen.gd/.tscn`
- `Core/Shop/shop_runtime.gd`
- `Scenes/Exploration/shop_panel.gd`

数据：

- `rewards/reward_profiles.csv`
- `rewards/reward_pools.csv`
- `rewards/reward_entries.csv`
- `rewards/buffs.csv`
- `shops/shops.csv`

规则：

- 战斗胜利后三选一，可跳过。
- 掉落类型：固定 / 该类型随机 / 全局随机。
- 可掉卡牌、技能、金币、BUFF。
- 怪物分类直接用 `enemy.type`，不要新增 `reward_type`。
- 奖励池按怪物类型 / 档案取并集。
- BUFF 是跨战斗持续状态，当前 3 个：`火焰祝福`、`铁誓`、`快速学习`。
- 每个 BUFF 有固定槽位式配置，主要用 `pre_battle_statuses` 做开场效果。
- 当前 3 个奖励档案、10 个奖励池。

### 4.8 详情 / 帮助 / 百科

实现：

- `Core/Details/detail_payload.gd`
- `Core/Details/detail_service.gd`
- `Core/Details/detail_hover.gd`
- `Core/Details/detail_icon_registry.gd`
- `Core/Details/term_linker.gd`
- `Core/Details/encyclopedia_service.gd`
- `Scenes/UI/help_panel.gd/.tscn`

行为：

- 悬停 0.5s 简版，2.0s 完整版。
- Tab 固定，Esc 取消固定，不暂停游戏。
- 固定态会动态刷新。
- 已接入卡牌、状态、卡牌状态、敌人、词条、技能、时间轴 Token、随从、环境、BUFF、奖励、商店、塔罗、局势面板。
- 帮助三页：基本概念 / 操作指南 / 百科。
- 百科 13 条；正文中的专有名词自动加粗 + 跳转链接。
- 日志面板 Enter / F2 唤起，Tab 切简略 / 详细。

### 4.9 随从

实现：

- `Core/Companions/`
- `CustomResources/companion_data.gd`
- `Battle/companion_controller.gd`
- `Battle/companion_view.gd`
- `Core/Effects/grant_companion_effect.gd`

数据：

- `Design/Tables/companions/companions.csv`
- `companion_effects.csv`

规则：

- 默认上限 1。
- 无 HP / 牌 / 技能。
- 回合末、敌方行动前执行固定效果。
- 存档 / 读档。
- 当前 2 个：`village_guard`（4 护甲）、`hunting_hound`（3 伤害）。

### 4.10 抽卡判定

实现：

- `CustomResources/card_check_node.gd`
- `Core/Check/card_check_evaluator.gd`
- `Scenes/Exploration/card_check_panel.gd/.tscn`

规则：

- 从抽牌堆 / 弃牌堆 / 销毁堆随机取样，**不改动牌堆**。
- 支持点数 / 花色 / 颜色 / 奇偶。
- 支持 ANY / ALL / COUNT / SUM / HIGHEST / LOWEST。
- 支持 value / count 修正。
- 展示抽到的牌，玩家点继续后才进入成功 / 失败分支。
- 当前成功 = branch1，失败 = branch2；branch3/4 的“大成功 / 大失败”规则还没定，**不要擅自实现**。

### 4.11 节点 / 探索 / 塔罗

核心：

- `CustomResources/explore_node_base.gd`
- `CustomResources/explore_option.gd`
- `Scenes/Exploration/exploration_manager.gd`
- `Core/Run/node_index.gd`
- `Core/Nodes/node_csv.gd`
- `Core/Nodes/node_index_builder.gd`
- `Generated/node_index.gd`

当前模型：

- 节点 ID 全局唯一。
- 节点 `.tres` 在 `Data/Tarot/<stage>/nodes/<type>/`。
- 类型：`narrative` / `choice` / `battle` / `shop` / `settlement` / `card_check`。
- 每个 stage 每个类型一张 CSV：`Design/Tables/tarot/<stage>/<type>_nodes.csv`。
- 嵌套结构（`StatEffect` / `ConfiguredEffect` / `ConditionData` / `ExploreOption`）用 JSON 单元格保存。
- 允许 DAG，允许重复访问共享节点。
- 固定四分支：

```text
branch1_flag/op/value/target
branch2_...
branch3_...
branch4_...
```

- `target` 空 = 不使用；`flag` 空 = 无条件。
- 按 1→4 匹配，先满足先走；都不满足回退 `next_node_id`。
- Choice 选项可以用 `branch_index` 指定走哪个分支。
- `on_complete_effects` 在完成时、分支判断前执行。
- `flags` 是 `Dictionary`（name → int），旧字符串数组存档会迁移为 1。
- Settlement 留空 = 结束周目；有 next = 继续。
- `unlock_hint` 会显示在结算副标题下。
- `node_csv_cli import --apply` 成功后会重建节点索引。
- DAG 校验已做：目标存在、ID 全局唯一、无环、自环、全局重复 ID。

当前 21 个节点：

```text
narrative 9 / choice 5 / battle 5 / shop 1 / settlement 1 / card_check 0
```

战斗失败默认走 `run_failed` → `RunManager.end_run()` 返回主菜单；战斗节点仍保留 `victory_next_node` / `defeat_next_node` 兼容字段，失败分支可单独配置。

---

## 5. 当前内容数量

以 CSV 为准：

| 内容 | 数量 | 数据源 |
|---|---:|---|
| 卡牌 | 66 | `cards/cards.csv` |
| 特殊卡牌效果 | 26 | `cards/card_special*.csv` |
| 玩家技能 | 42 | `skills/skills.csv` |
| 战斗状态 | 19 | `statuses/statuses.csv` |
| 卡牌状态 | 9 | `card_statuses/card_statuses.csv` |
| 长期增益 | 3 | `rewards/buffs.csv` |
| 敌人 | 14 | `enemies/enemies.csv` |
| 敌方技能 | 35 | `enemy_skills/enemy_skills.csv` |
| 敌人词条 | 18 | `enemy_traits/enemy_traits.csv` |
| 战斗 | 8 | `battles/battles.csv` |
| 环境 | 17 | `environments/environments.csv` |
| 随从 | 2 | `companions/companions.csv` |
| 百科 | 13 | `encyclopedia/encyclopedia.csv` |
| 塔罗牌 | 24 | `tarot/**/cards.csv` |
| 探索节点 | 21 | `tarot/**/*_nodes.csv` |
| 奖励档案 / 池 | 3 / 10 | `rewards/*.csv` |
| 商店 | 1 | `shops/shops.csv` |

内容盘点口径：

```text
状态 28 = 战斗状态 17 + 卡牌状态 8 + 长期增益 3
技能 66 = 玩家技能 42 + 敌方技能 24
词条 13
总计 107 个条目
```

---

## 6. 最近完成的内容

### 6.1 1.8 系统

- 怪物词条系统。
- 卡牌状态系统。
- 共享时间轴与混沌因子。
- 奖励系统。

### 6.2 1.9 系统

- 完整详情 / 悬停 / 固定。
- 帮助三页 + 百科 + 术语跳转。
- 随从系统。
- 抽卡判定节点。
- 节点模型迁移：全局 ID + stage 文件夹 + 固定四分支 + flag int + DAG + 分类型 CSV。
- 节点索引与 DAG 校验。

### 6.2.1 1.10 内容与修复

- 新敌人：`skin_stitcher` 缝皮人、`spindle_body` 纺锤体、`strangler_mother` 缢母 + 召唤物 `strangler_cocoon` 缢茧 / `strangler_puppet` 缢偶。
- 新机制：关联/维持状态（抽离/吸取）、层数缩放触发、莫比乌斯、进化、牵绳提线（强制随机出牌）、召唤空位与 5 敌人全局上限、`stitched` 手牌状态、`-N` 连续受伤反馈、非法出牌红色提示。
- 审计修复：战斗失败软锁（`run_failed` 监听）；存档升级 v3（v2 自动迁移、损坏档保留不删、临时文件写入、未知卡牌/技能读档告警、按 `run_config_id` 恢复）；统一周目 RNG（洗牌/随机索引/奖励/随机卡/金币），RNG 状态随存档保存；战斗统计真实记录伤害/摧毁/出手数；探索外伤害最低保留 1 HP；新增 `test_effect_stack` / `test_audit_fixes` / `test_csv_sync`；测试不再断言词条/卡牌状态绝对数量。
- 新敌人立绘：`Art/Enemies/strangler_mother.webp` / `strangler_cocoon.webp` / `strangler_puppet.webp`。
- 二次审计修复：新塔罗流程写入 `deck_consuming` / `current_card_id`（奖励档案与已翻开历史恢复生效）；剩余全局随机统一到周目 RNG；CSV 导入 JSON 严格校验、导入缓存（dry-run 约 24s → 4.6s）、写入失败不删孤儿、CSV/注册表写入改临时文件替换；详情面板相同 payload 跳过重建、术语链接转义 `[`；塔罗抽牌状态机异步回调校验当前状态；状态图标拼写修正（`divine_shield.png` / `poison.png` / `thorns.png`）。

### 6.3 最新敌人

- `silk_knot_mite` 线结螨
- `spindle_larva` 纺锤幼体
- `throat_ripper` 裂喉
- `blind_sac` 盲囊

`裂喉` 词条：

```text
弱点（炽热）3 / 弱点（寒冷）3 / 突袭 / 命线收束
```

`盲囊`：

```text
HP 20 / 威势 4 / 危险度 2
弱点（炽热）3 / 弱点（寒冷）3 / 厚皮 1 / 命线收束
技能：囊触 / 缩茧
立绘：res://Art/Enemies/mangnang.png
```

`厚皮` 是参数化词条：

```json
{"id":"thick_skin","amount":1}
```

已接入 `EnemyTraitHandler.modify_incoming_damage()`、`EnemyTraitComponent` 和 `BattleAPI` 的普通伤害 / 无视护甲伤害。

### 6.4 内容盘点 PDF

- `开发文档/WvsC_已实装内容盘点_状态技能词条.pdf`
- `开发文档/WvsC_已实装内容盘点_状态技能词条.pptx`

15 页，按 28 状态 / 66 技能 / 13 词条逐条列出。

---

## 7. 验证与基线

2026-12-18 最新验证：

- 全量测试：60 个 `.tscn`，**60/60 通过**，退出码全 0。
- `csv_cli import all --dry`：20 张表，0 新增 / 0 修改 / 0 删除。
- `node_csv_cli import`：21 个节点，`written=0`、`orphans=0`。
- 节点索引：21 个。
- 内容盘点 PDF：15 页（1.8 口径）。

关键测试：

- `test_node_csv`：节点索引、节点 CSV、DAG 校验、分支迁移。
- `test_node_routing`：flag、四分支、完成效果、Settlement 继续。
- `test_csv_roundtrip`：CSV 往返。
- `test_enemy_traits`：13 个词条、厚皮、盲囊、裂喉、命线收束、丝腺。
- `test_card_status`：8 个卡牌状态。
- `test_time_axis`：共享时间轴。
- `test_rewards`：奖励。
- `test_details`：详情 / 帮助 / 百科。
- `test_companions`：随从。
- `test_card_check`：抽卡判定。
- `test_pounce`：扑击。
- `test_wounded_status` / `test_bound_status`：受伤 / 束缚。
- `test_reduce_block_effect`：削甲。
- `test_hand_selection`：手牌选择。

测试注意事项：

- 测试不是 GUT，是自建 headless 场景。
- 成功输出 `ALL PASS`。
- 测试结束统一走 `Core/Debug/headless_exit.gd`，避免进程退出抖动。
- 新增节点时，`tests/test_node_csv.gd` 里有硬编码的节点数断言 `21`，记得同步。
- 词条 / 卡牌状态总数量已改为下限断言；新增内容后跑 `test_csv_sync` 确认 CSV 与 `Data/`、`Generated/` 一致。
- 存档版本当前为 v3（`SaveManager.SAVE_VERSION`），改存档结构时递增版本并在 `_migrate_save` 补迁移。

---

## 8. 已知问题 / 未完成项

### 8.1 数据问题

1. **`pounce` 扑击**
   - 效果已实现，挂在 `裂喉` 上。
   - `Design/Tables/enemy_skills/enemy_skills.csv` 里的 `skill_name` 还是 `??`，`description` 还是 `?`。
   - 内容盘点 PDF 里用 `扑击*` 做了展示，并在末页标注。
   - 下一步应由策划给正式名称和描述。

2. **`single_diamond` 钻石护体**
   - 描述写“获得 2 点护甲”。
   - `skill_effects.csv` 实际效果是 `block 1`。
   - 内容盘点按效果表展示为 1，并在末页标注。
   - **不要静默改数值，先确认哪个是正确值。**

3. **`bone_spike` 弹刺**
   - 已实现 `1 穿刺伤害 + 1 层受伤`。
   - 当前没有挂到任何敌人（`enemies.csv` 没有引用）。
   - 要么分配给线结螨 / 其他敌人，要么标为草案。

### 8.2 规则未定

4. **CardCheck 大成功 / 大失败**
   - 当前只使用 branch1 成功、branch2 失败。
   - branch3 / branch4 的规则用户明确说“还没想好”，不要擅自补。

5. **Battle 失败分支**
   - 当前设定下战斗失败 = Game Over，所以 branch2/3/4 基本不用。
   - 旧字段 `victory_next_node` / `defeat_next_node` 还在，迁移数据里与 branch1/2 同步保留。
   - 测试 `test_node_csv` 明确断言了旧字段仍保留，移除前先改测试和用户确认。

6. **旧兼容字段**
   - `BattleNode.victory_next_node` / `defeat_next_node`。
   - `ExploreOption.effect`（旧 StatEffect 路径）。
   - `DiceCheckNode` 仍存在，但没有进入节点 CSV 类型列表，当前也没有内容使用。
   - 新内容优先用：
     - 四分支：`branch1..4_target`
     - 选后效果：`on_select_effects`
     - 完成效果：`on_complete_effects`
     - flag：`set_flag` 效果
   - 不要为了“清理”一次性删掉旧字段，容易打断现有 21 个节点和测试。

7. **EffectNode 未实现**
   - 当前节点类型只有 6 种。
   - 需要“纯效果节点”时，用 `on_enter_effect` / `on_complete_effects` / `on_select_effects` 组合，或和用户确认后再加第 7 种类型。

### 8.3 文档过期

`开发文档/策划设计手册-现有内容与可实现效果.md` 里这些数字已过期：

- 角色状态写 16，实际 17。
- 卡牌状态写 7，实际 8。
- 怪物写 4 只 / 21 技能 / 10 词条，实际 8 只 / 24 技能 / 13 词条。
- 测试写 51，实际 53。

框架说明仍然可用，但**数量、敌人名单、技能清单以 CSV 和新的内容盘点 PDF 为准**。

---

## 9. 建议的下一步

按风险从低到高：

1. **先保护工作区**
   - 确认这堆未提交改动属于当前版本。
   - 建议按逻辑分几次 commit，不要 `git add -A` 一把梭。
   - 在任何重构前先备份 / 分支。

2. **修数据小坑**
   - 给 `pounce` 正式名称和描述。
   - 确认 `single_diamond` 是 1 还是 2 护甲。
   - 决定 `bone_spike` 挂给谁，或标记为草案。
   - 缢母 / 缢茧 / 缢偶的立绘为 seedance 生成占位（webp），后续可替换为正式美术。

3. **等用户定 CardCheck 3/4**
   - 再实现大成功 / 大失败。
   - 同时补 `card_check_nodes.csv` 的实际内容（当前 0 个节点）。

4. **清理旧兼容层（要用户确认）**
   - 移除 `victory_next_node` / `defeat_next_node`。
   - 评估 `ExploreOption.effect` 是否全部迁到 `on_select_effects`。
   - 评估 `DiceCheckNode` 是否删除或迁移。
   - 每一步都先改数据、再改测试。

5. **继续扩内容**
   - 新卡 / 新技能 / 新词条 / 新敌人优先复用现有 CSV + 效果别名。
   - 新机制先做最小可用版本，再补数据。
   - 不要一次引入多个新系统。

6. **更新文档**
   - 策划手册的数量统计。
   - `Demo1.7.md` 的测试数。
   - 新增内容后重新生成内容盘点 PDF。

---

## 10. 新增内容的操作路径

### 10.1 新状态

1. 改 `Design/Tables/statuses/statuses.csv`。
2. 如需触发器，改 `status_triggers.csv` / `status_trigger_effects.csv`。
3. 如需施加 / 移除效果，改 `status_apply_effects.csv` / `status_remove_effects.csv`。
4. `csv_cli import all --dry` → `import all`。
5. 跑 `test_damage_interactions` / `test_status_source`。

### 10.2 新卡牌状态

1. 改 `Design/Tables/card_statuses/card_statuses.csv`。
2. 需要触发时改 `card_status_triggers.csv` / `card_status_trigger_effects.csv`。
3. 导入 CSV。
4. 跑 `test_card_status`。

### 10.3 新词条

1. 改 `Design/Tables/enemy_traits/enemy_traits.csv`。
2. 在 `Core/Traits/handlers/` 加 handler。
3. 在 `Core/Traits/enemy_trait_component.gd` 的 `HANDLERS` 注册。
4. 在 `enemies.csv` 的 `traits` JSON 里引用。
5. 导入 CSV。
6. 跑 `test_enemy_traits`，并更新硬编码数量。

### 10.4 新玩家技能 / 卡牌

1. 改 `skills.csv` + `skill_effects.csv`，或 `cards.csv` + `card_special*.csv`。
2. `csv_cli import all --dry`。
3. `csv_cli import all`。
4. 跑 `test_skill_params` / `test_p1_cards` / `test_effect_loading`。

### 10.5 新敌人 / 战斗

1. 改 `enemies.csv`、`enemy_skills.csv`、`enemy_skill_effects.csv`。
2. 改 `battles.csv`。
3. 导入 CSV。
4. 跑 `test_enemy_battle_smoke` / `test_enemy_plan_timing`。

### 10.6 新探索节点

1. 改 `Design/Tables/tarot/<stage>/<type>_nodes.csv`。
2. 嵌套字段用 JSON 单元格。
3. `node_csv_cli import` 先 dry-run。
4. `node_csv_cli import --apply`。
5. 索引会自动重建；必要时跑 `node_index_cli`。
6. 跑 `test_node_csv` / `test_node_routing`。
7. 新增节点后同步 `test_node_csv` 的 `21` 断言。

---

## 11. 协作约定

- 用户使用中文，回复用中文。
- 用户偏好**一个 P 一个 P 增量推进**，不要一次铺开多个系统。
- 先机制，后内容；不要未经要求大批改数值。
- 不要额外添加用户没要求的抽象、配置项或“以后可能用”的代码。
- 改代码前先看：调用方、测试、数据、生成物、文档。
- 数据改动后必须跑 dry-run 和相关测试。
- 不要擅自改 `pounce` / `single_diamond` 这类待确认数据。
- 不要删除旧的 `.tres` / `.uid` / 文档；当前工作区没有版本保护。

---

## 12. 关键文件索引

| 路径 | 作用 |
|---|---|
| `Scenes/Exploration/exploration_manager.gd` | 节点进入、完成、四分支、Settlement、CardCheck |
| `Global/run_manager.gd` | 周目状态、效果执行、奖励、存读档 |
| `Global/battle_api.gd` | 伤害、护甲、词条减伤、战斗 API |
| `Global/events.gd` | 全局事件总线 |
| `Core/Combat/time_axis.gd` | 共享时间轴 |
| `Core/Traits/enemy_trait_component.gd` | 词条挂载与分发 |
| `Core/Traits/handlers/thick_skin_trait.gd` | 厚皮减伤 |
| `Core/Cards/card_status_service.gd` | 卡牌状态 |
| `Core/Check/card_check_evaluator.gd` | 抽卡判定 |
| `Core/Details/detail_service.gd` | 详情悬停 / 固定 |
| `Core/Details/encyclopedia_service.gd` | 百科 |
| `Core/Companions/` | 随从 |
| `Core/Rewards/` | 奖励 |
| `Core/Nodes/node_csv.gd` | 节点 CSV 编解码 |
| `Core/Nodes/node_index_builder.gd` | 节点索引生成 |
| `Generated/node_index.gd` | 21 节点 ID → 路径 |
| `Design/Tables/` | CSV 唯一数据源 |
| `tools/csv_cli.tscn` | 普通 CSV 工具 |
| `tools/node_csv_cli.tscn` | 节点 CSV 工具 |
| `tools/node_index_cli.tscn` | 节点索引工具 |
| `tests/test_node_csv.gd` | 节点 CSV / DAG 验收 |
| `tests/test_enemy_traits.gd` | 词条验收 |
| `开发文档/CSV配置工具-速查卡.md` | 日常改表必读 |
| `开发文档/WvsC_已实装内容盘点_状态技能词条.pdf` | 当前内容全量清单 |

---

## 13. 接手后的第一小时

1. 读本文件 + CSV 速查卡。
2. `git status` 确认当前未提交改动，不要 reset。
3. 跑一次 `csv_cli import all --dry`，确认 20 张表 0 差异。
4. 跑一次 `node_csv_cli import`，确认 21 节点 0 写入。
5. 跑 `test_node_csv` 和 `test_enemy_traits`。
6. 问用户这轮要做的 P 是什么；不要自行决定大重构。
7. 如果只是继续内容，按第 10 节流程加 CSV，不要先改代码。
