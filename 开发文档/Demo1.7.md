# Demo 1.7 — 项目现状与交接文档

> **1.8-P1/P2/P3/P4 已实施（2026-11-17）**：怪物词条 + 卡牌状态 + 共享时间轴/混沌因子 + 奖励系统。
> 最新现状以 `Demo1.8-P1` / `P2` / `P3` / `P4` 文档为准；
> 本文的「14 状态 / 32 测试」是 1.7 基线，当前为 **16 状态 / 7 卡牌状态 / 10 词条 / 2 随从 / 51 测试**。
> Boss/祭司已挂「混沌因子」；奖励已接恶魔/死神/世界档案与 3 个 BUFF。

> **新 Agent 先读这一篇。**
> 当前基线：`1.7.x`，已完成 1.7（P1/P2/P3）卡牌/技能/商店、1.7.2 变牌、1.7.3 天气/场地、伤害类型与弱点/抗力/免疫系统。
> 最近提交：`e9b2d2e 伤害类型与弱点/抗力/免疫通用状态 + 荆棘嗜血通用触发`
> 验证：**32/32 测试通过**，CSV 全量导入 **0 差异**
> 数据规模：**66 张卡 / 42 个技能 / 14 个状态 / 17 个环境 / 4 场战斗 / 22 张塔罗 / 1 个商店**

---

## 0. 30 秒速览

| 项 | 内容 |
|---|---|
| 项目 | WvsC — 单机扑克牌构筑 Roguelike |
| 引擎 | Godot **4.7.2**，GL Compatibility，GDScript |
| 根目录 | `D:\Creation\WvsC` |
| 数据源 | 策划只改 CSV：`Design/Tables/` |
| 生成物 | `Data/` 下的 `.tres`、`Generated/*_registry.gd` **不要手改** |
| 测试 | `tests/test_*.tscn`，headless Godot |
| 当前重点 | 1.7 内容收尾：环境/伤害交互内容填充、平衡、UI、下一版本规划 |

**开工前必做**

1. 运行全部 32 个测试，确认 `32/32 ALL PASS`。
2. 运行 `import all --dry`，确认全部 `0 新增 / 0 修改 / 0 删除`。
3. 先读本文件；需要细节再读对应子文档（见 §10）。

**不能做的事**

- 不要手改 `Data/` 下的 `.tres`：下次 `import all` 会被 CSV 覆盖。
- 不要删除 `Design/.gdignore`。
- CSV 必须保持 UTF-8（当前文件多为 UTF-8 BOM + CRLF）。
- 不要直接改 `Generated/` 下的注册表；用 CSV 工具重新生成。

---

## 1. 环境与快速验证

### 1.1 环境

- Windows + PowerShell 5.1
- Godot 4.7.2（Steam）
- 无需额外依赖；CSV 工具在项目内 `addons/csv_tres/`

### 1.2 常用命令

```powershell
$GD = "D:\En\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"

# 全部测试（当前 32 个）
$tests = Get-ChildItem "D:\Creation\WvsC\tests" -Filter "test_*.tscn" | % BaseName | Sort-Object
foreach ($t in $tests) {
  $out = & $GD --headless --path "D:\Creation\WvsC" --quit-after 3000 "res://tests/$t.tscn" 2>&1 | Out-String
  if ($out -match "ALL PASS") { "[PASS] $t" } else { "[FAIL] $t"; $out }
}

# CSV dry-run / 实际导入 / 反向导出
& $GD --headless --path "D:\Creation\WvsC" --quit-after 3000 "res://tools/csv_cli.tscn" -- import all --dry
& $GD --headless --path "D:\Creation\WvsC" --quit-after 3000 "res://tools/csv_cli.tscn" -- import all
& $GD --headless --path "D:\Creation\WvsC" --quit-after 3000 "res://tools/csv_cli.tscn" -- export all

# 只重生成注册表
& $GD --headless --path "D:\Creation\WvsC" --quit-after 3000 "res://tools/csv_cli.tscn" -- registry

# 生成策划文档 PDF
python "D:\Creation\WvsC\tools\md2pdf.py"
```

### 1.3 最近验证结果

```text
测试：32 / 32 ALL PASS
CSV：enemies 4 / enemy_skills 17 / skills 42 / statuses 14 / battles 4
     cards 66 / campaigns 1 / characters 1 / shops 1 / environments 17
     tarot_hidden 2 / tarot_stage1_abyss_whispers 22 / deck 1
     全部 0 新增 / 0 修改 / 0 删除
```

---

## 2. 项目结构

```text
D:\Creation\WvsC\
├─ Battle/                 # 战斗场景、控制器、敌人、遗物
├─ Core/
│  ├─ Cards/               # CardInstance / 变牌
│  ├─ Combat/              # DamageTypes 等战斗基础定义
│  ├─ Effects/             # 所有效果实现
│  ├─ Environment/         # 天气/场地状态与战斗管理器
│  ├─ Query/               # BattleQuery / BattleInfoQuery 条件查询
│  ├─ Shop/                # 商店运行时与定价
│  ├─ Status/              # 状态运行时与 StatusComponent
│  └─ ...
├─ CustomResources/        # CardData / Skill / StatusData / EnvironmentData 等 Resource
├─ Data/                   # 由 CSV 生成的 .tres（不要手改）
├─ Design/Tables/          # 唯一策划数据源 CSV
├─ Generated/              # 自动生成的注册表（不要手改）
├─ Global/                 # Events / RunManager / BattleAPI / DisplayMode 等 Autoload
├─ Scenes/UI/              # 菜单、战斗 HUD、状态条、天气 HUD、情况面板
├─ tests/                  # headless 回归测试
├─ tools/                  # csv_cli、md2pdf
└─ 版本/                   # 本地构建产物（未纳入 Git）
```

### 2.1 主要数据表

| 表 | 内容 |
|---|---|
| `cards/cards.csv` + `card_special_effects.csv` | 卡牌与特殊效果 |
| `skills/skills.csv` + `skill_effects.csv` | 技能与效果 |
| `statuses/statuses.csv` + 触发器/效果子表 | 状态定义 |
| `shops/shops.csv` | 商店配置 |
| `battles/battles.csv` | 战斗配置、初始天气/场地 |
| `environments/environments.csv` + 触发器子表 | 天气/场地 |
| `tarot/...` | 塔罗牌与事件 |
| `enemies/` / `enemy_skills/` | 敌人与敌方技能 |
| `characters/` / `campaigns/` | 角色初始牌组与流程 |

---

## 3. 当前数据规模

| 数据 | 数量 | 说明 |
|---|---:|---|
| `cards.csv` | **66** | 含普通牌、JQK、大小王、特殊牌/变牌 |
| `skills.csv` | **42** | 基础 + P2 新技能 + 变牌技能 |
| `statuses.csv` | **14** | 11 个原有状态 + `weakness` / `resistance` / `immunity` |
| `shops.csv` | **1** | `hermit_shop` |
| `battles.csv` | **4** | 普通/精英/Boss/事件 |
| `environments.csv` | **17** | 宁静 + 天气1~8；虚空 + 场地2~8 |
| 塔罗 stage1 | **22** | `tarot_stage1_abyss_whispers` |
| 敌人 | **4** | 敌人配置 |
| 敌方技能 | **17** | 敌方技能表 |
| 测试 | **32** | headless 回归 |

默认环境：

```text
天气：宁静 / serenity / -1（常态）
场地：虚空 / void / -1（常态）
```

---

## 4. 1.7 已完成系统

### 4.1 P1：卡牌数据地基

- A~10 普通牌全部 CSV 化，共 40 张；卡牌 id 为 `spades_a` / `diamonds_10` 形式。
- `CharacterData.starting_deck` 决定初始牌组；`DeckFactory` 不再自动追加所有卡。
- 旧存档 id 兼容：`0_1 → spades_a`，`3_10 → diamonds_10`。
- `CardData.rarity`：Common / Uncommon / Rare / Legendary。
- 卡面小字标签：普通牌自动显示花色/点数。
- 7 张特殊牌 + `card_special_effects.csv` 的 `parent/branch` 控制流。
- J 牌 `hold` 效果使用 `passive_bonus`；支持 `battle_start_only`。

### 4.2 P2：技能槽位

- `CharacterStats.skill_slots` 是技能唯一事实源。
- `skills` 只用于展示/存档兼容。
- 技能购买后固定写入对应 `slot`；不能把技能移到别的槽位。
- 存档格式：`skill_slots: {slot: skill_id}`。
- 控制台：`LearnSkill <槽位> <技能id>`。

### 4.3 P3：商店

- `ShopRuntime`：货架、稀有度权重、刷新、删牌。
- 卡池排除大小王；`include_normal_cards=false` 时排除 A~10。
- 技能池只包含有 `slot` 或可由 `pattern_type` 推导槽位的技能。
- 价格按稀有度：Common 5±1 / Uncommon 8±2 / Rare 12±3 / Legendary 20±4。
- **每店最多删 1 张牌**（`max_removes=1`）。
- `RunState.shop_state` 持久化购买/刷新/删牌状态。
- 商店 UI 目前是运行时列表，无卡面/悬停详情/确认弹窗。

### 4.4 变牌系统（1.7.2）

核心：

```text
Core/Cards/card_transform.gd
Core/Cards/card_instance.gd
Core/Cards/card_transform_service.gd
Core/Effects/transform_card_effect.gd
```

规则：

- 支持 `set_rank` / `set_suit` / `rank_delta` / `become` / `copy_rank`。
- 普通牌升/降越界循环：K+1=A，A-1=K。
- `become` **清空旧变化**，整张牌变成目标牌。
- 大小王不能被变，也不能作为 `become` 目标。
- 已进入弃牌堆的牌，`until_discard` 变化在下次进入弃牌堆时失效。
- 敌方牌变牌已实现 `copy_rank`，完整敌方变牌留到下一阶段。
- 4 个变牌技能 + 4 张 K 牌；详见 `变牌内容-4技能4K-设计.md`。

### 4.5 天气 / 场地（1.7.3）

```text
Core/Environment/environment_state.gd
Core/Environment/battle_environment.gd
Core/Environment/environment_library.gd
CustomResources/environment_data.gd
CustomResources/environment_trigger.gd
Scenes/UI/environment_hud.tscn
```

规则：

- 同时只有 **1 天气 + 1 场地**。
- 默认：天气 `宁静` / `serenity`，场地 `虚空` / `void`。
- 新环境替换旧环境；同 id 可刷新/延长。
- 非默认环境自然结束 → 回到默认；被替换 → 不触发回默认。
- 计时：
  - 战斗内：完整一轮（玩家 + 敌方）-1。
  - 战斗外：每翻 1 张塔罗牌 -1。
  - 默认环境不 tick。
- `RunState.environment_state` 跨战斗持久化。
- `BattleConfig.initial_weather` / `initial_field` 可指定战斗初始环境。
- 条件：`info.weather_id` / `info.weather_remaining` / `q.weather_is()`；场地同理。
- 效果别名：`set_environment` / `set_weather` / `set_field`。
- `EnvironmentHUD` 已加入 `battle.tscn`，显示天气/场地/剩余轮数。

当前 `weather_1`~`weather_8`、`field_2`~`field_8` 只是占位，数值/触发器/图标待填。

### 4.6 伤害类型与弱点 / 抗力 / 免疫

核心：

```text
Core/Combat/damage_types.gd
CustomResources/status_data.gd
Core/Status/status.gd
Core/Status/status_component.gd
Core/Effects/damage_effect.gd
Core/Effects/dot_damage_effect.gd
Core/Effects/apply_status_effect.gd
```

伤害类型：

```text
物理：slash 挥砍 / pierce 穿刺 / blunt 钝击
元素：burn 灼烧 / freeze 冷冻 / poison 毒素 / force 力场 / psychic 心灵 / radiant 光耀 / necrotic 暗蚀
```

- 空值或旧版 `physical` 统一归一化为 `slash`。
- `DamageTypes.is_physical()` 判断物理类型。

状态只有 3 个通用状态：

```text
weakness    弱点
resistance  抗力
immunity    免疫
```

- 伤害类型在**施加时**绑定，不按类型生成 30 个状态。
- `weakness` / `resistance` 使用 `Max` 聚合：多个同类取最高，不叠加。
- `immunity` 使用 `Unique`：只判断存在，不叠层。
- 同一个通用状态可以同时存在不同伤害类型的实例，互不影响。
- 持续时间用 `duration`：`-1` 常驻，`3` 持续 3 回合；只按携带者回合倒计时。
- 常驻状态（J 牌持有效果）不填 `duration` 或填 `-1`。

伤害结算顺序：

```text
基础 + 力量 + 弱点 - 抗力 - 固定减伤
→ 免疫则 0
→ × 易伤 × 环境倍率
→ 护甲吸收
```

DoT：

- 不吃力量、易伤、固定减伤。
- 仍然吃弱点 / 抗力 / 免疫。
- 当前临时规则：荆棘、嗜血护符对**通用伤害**触发；0 伤害不触发荆棘。

### 4.7 UI / 显示

- F11：全屏/窗口化切换（`Global/display_mode.gd`）。
- 主菜单有窗口化按钮；游戏内 F1 菜单也有。
- 情况面板读取实时牌堆；购买技能、持有效果牌销毁后会刷新。
- 状态条 `/Scenes/UI/status_bar_ui.gd` 已加入：
  - `weakness` / `resistance` / `immunity` 通用图标占位。
  - 新状态暂无独立美术，先用 `vulnerable` / `avalon_protection` / `divne_shield` 图标。

### 4.8 测试覆盖（32 个）

| 领域 | 主要测试 |
|---|---|
| 卡牌/技能/商店 | `test_p1_cards` / `test_skill_slots` / `test_shop_runtime` / `test_card_transform` |
| 环境/伤害/状态 | `test_environment` / `test_damage_interactions` / `test_status_source` / `test_hold_destroy` |
| 战斗/查询/效果 | `test_battle_query` / `test_battle_log` / `test_control_flow` / `test_skill_resolver_chain` / `test_skill_params` |
| 敌人/牌堆 | `test_enemy_battle_smoke` / `test_enemy_plan_timing` / `test_enemy_turn_planner` / `test_monster_deck` |
| 塔罗/存档 | `test_tarot_*` / `test_save_load_*` / `test_run_seed` / `test_seed_ui_smoke` |
| CSV 往返 | `test_csv_roundtrip` |
| UI 冒烟 | `test_situation_panel` / `test_seed_ui_smoke` |

---

## 5. 关键规则（不要破坏）

1. **CSV 是唯一数据源**：`.tres` 是生成物；手改会在下次 `import all` 被覆盖。
2. **`skill_slots` 是技能唯一事实源**；`skills` 只做展示/旧存档兼容。
3. **技能槽位固定**：购买技能直接顶替该槽位，不能移动槽位。
4. **每店最多删 1 张牌**。
5. **初始牌组由 `CharacterData.starting_deck` 决定**，不要恢复“自动加入全部普通牌”。
6. **`hold` 牌每次牌库变化重新计算**；`battle_start_only` 只执行一次。
7. **`heal` = 从弃牌堆回收到抽牌堆**，不是回 HP；`heal_bonus` 影响回收数量。
8. **`card_special_effects` 使用 `parent/branch`**；技能子表使用 `parent/slot`，不要混用。
9. **变牌 `become` 会清空旧变化**；`copy_rank` 只复制点数。
10. **环境自然结束回默认，被替换不回默认**；默认环境不 tick。
11. **伤害先加减再乘除**：弱点/抗力/固定减伤在易伤之前。
12. **`weakness` / `resistance` 用 `Max`，`immunity` 用 `Unique`**；不要恢复 30 个按类型状态。
13. **`apply_status` 的 `damage_type` 列用于绑定弱点/抗力/免疫类型**。
14. **修改 CSV 前先 `export all` 对照当前 `.tres`**，再 `import all --dry` 确认 0 差异。
15. **`Generated/` 与 `Data/` 不手改**；用 `csv_cli` 重新生成。

---

## 6. 已知限制 / 易踩坑

| 问题 | 说明 |
|---|---|
| 环境内容为空 | `weather_1`~`weather_8` / `field_2`~`field_8` 只有占位，没有实际 modifiers/triggers |
| 伤害交互内容未铺 | 3 个通用状态已可用，但卡牌/技能/敌人尚未大量配置 |
| 状态图标占位 | 弱点/抗力/免疫没有独立美术，状态条用通用图标 |
| 商店 UI | 运行时列表，无卡面/悬停详情/确认弹窗 |
| 战斗选择 UI | 还没有完整选牌/选目标的战斗界面 |
| 遗物系统 | 暂未计划实装；目前只有 `relics` 的 id 记录 |
| 敌方变牌 | `copy_rank` 已可用，完整敌方变牌在下一阶段 |
| 玩家 HP / 失败条件 | 玩家受伤主要走牌堆（弃牌），`PlayerLifeComponent.is_dead()` 恒为 false；`CharacterStats.current_hp` 是另一套持久数值，写 `caster_hp` 条件前先确认来源 |
| 商店卡池 | 排除大小王；默认排除 A~10 |
| 商店技能池 | 只包含有 `slot` 的技能 |
| 塔罗文件名 | 文件名 ≠ `card_id`；不要删除 `card_hermit.tres` 这类原文件 |
| `DeckFactory` | 只读 `starting_deck`，不要恢复自动追加 |
| 构建产物 | `版本/` 为本地导出，未纳入 Git |
| 测试信号 | `damage_dealt` 等信号连接必须保持参数 arity 匹配，不要只靠默认值 |

---

## 7. 下一版本建议

按优先级：

1. **环境 E6 内容**
   - 给 `weather_1`~`weather_8` / `field_2`~`field_8` 填真实名称、描述、modifiers、触发器。
   - 补齐天气/场地图标。
   - 用塔罗、战斗初始配置、技能效果实际驱动环境。

2. **伤害交互内容**
   - 给技能/卡牌/敌人配置 `weakness` / `resistance` / `immunity`。
   - 重点验证：弱点 + 易伤顺序、抗力最低 0、免疫、DoT 吃交互。
   - 补齐状态图标与 UI 类型标识。

3. **敌人 / Boss / 塔罗**
   - 扩展敌人技能与 AI 条件。
   - 让塔罗事件真正改变天气/场地。
   - 增加对应回归测试。

4. **商店与平衡**
   - 校准金币曲线：战斗奖励、商品价格、刷新费用、删牌费用。
   - 商店 UI 详情/确认/刷新反馈。

5. **战斗 UI**
   - 选牌/选目标/确认流程。
   - 情况面板与状态栏信息密度优化。

6. **可选：遗物系统**
   - 目前未实现；若要做，先设计 `RelicData` 与商店/事件接入。

---

## 8. 最近提交

```text
e9b2d2e 伤害类型与弱点/抗力/免疫通用状态 + 荆棘嗜血通用触发
9009a6c demo1.7.3：天气/场地系统 + 显示模式 + 情况面板实时刷新
99953d5 fix: 修复 cleanse 签名冲突 / 变牌日志类型 / shader 路径大小写
1206642 demo1.7.2：卡牌数据地基 / 技能槽位 / 商店 / 变牌系统
6e81a5c demo1.6
```

提交本文件后，工作区通常只剩：

```text
?? 版本/
```

这是本地构建产物，不要提交。

---

## 9. 新增内容速查

### 9.1 加一张卡

1. 在 `Design/Tables/cards/cards.csv` 加行。
2. 特殊效果写 `card_special_effects.csv`，注意 `parent/branch`。
3. `import all --dry` → `import all`。
4. 补测试或运行全量测试。

### 9.2 加一个技能

1. `skills/skills.csv` 加行，填写 `slot`。
2. `skill_effects.csv` 加效果，注意 `parent/slot`。
3. 购买时直接顶替该槽位；不要设计“移动槽位”。

### 9.3 加一个状态

1. 在 `statuses/statuses.csv` 加行。
2. 触发器/效果写对应子表。
3. 若是弱点/抗力/免疫，优先复用 3 个通用状态，并在 `apply_status` 里传 `damage_type`。
4. 需要独立持续时间时传 `duration`。

### 9.4 加一个环境

1. `environments/environments.csv` 加行，填 `kind` / `default_duration` / `is_default` / `modifiers`。
2. 触发器写 `environment_triggers.csv` 与 `environment_trigger_effects.csv`。
3. `import all --dry` 检查 17 → 18 的新增数量。

### 9.5 新增测试

1. 在 `tests/` 新建 `test_xxx.gd` + `.tscn`。
2. 失败走 `get_tree().quit(1)`；成功走 `preload("res://Core/Debug/headless_exit.gd").success()`，规避 Godot 4.7.2 退出期引擎清理崩溃（详见该脚本注释）。
3. 测试场景根节点挂脚本即可。
4. 加入全量循环后确认 32 → 33。

---

## 10. 相关文档

| 文档 | 内容 |
|---|---|
| `开发文档/Demo1.7-P1-卡牌数据地基.md` | P1 卡牌 |
| `开发文档/Demo1.7-P2-技能槽位与草案技能.md` | P2 技能 |
| `开发文档/Demo1.7-P3-商店系统.md` | P3 商店 |
| `开发文档/Demo1.7.2-变牌系统.md` | 变牌系统 |
| `开发文档/Demo1.7.3-天气与场地系统.md` | E1-E5 环境 |
| `开发文档/伤害类型与弱点抗力免疫.md` | 伤害类型 / 3 通用状态 / 结算顺序 |
| `开发文档/变牌内容-4技能4K-设计.md` | 变牌技能与 K 牌 |
| `开发文档/CSV配置工具-策划操作指南.md` | 全部 CSV 字段与效果 |
| `开发文档/CSV配置工具-速查卡.md` | 快速查表 |
| `开发文档/策划设计手册-现有内容与可实现效果.md` | 现有内容 + 可落地设计配方 + 框架限制 |
| `开发文档/1.6-1.7新增技能与卡牌汇总.md` | 1.6-1.7 内容汇总 |

---

## 11. 给下一个 Agent 的一句话

> 先跑 **32/32 + CSV 0 差异**；把 CSV 当唯一数据源；不要手改 `.tres`；做内容优先填 `weather/field` 和弱点/抗力/免疫，不要重新引入 30 个按类型状态。

