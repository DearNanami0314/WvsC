# Demo 1.7 — 项目现状与交接文档

> **后续版本：`Demo1.7.2-变牌系统.md`**（在 1.7 基础上加入变牌核心效果）。

> 读者：接手本项目的开发者 / AI agent
> 版本：1.7（P1 卡牌数据地基 / P2 技能槽位与草案技能 / P3 商店系统）
> 替代：`Demo1.6.md`（架构与效果系统仍以 1.6 为基础；本文补充 1.7 变更）
> 最后验证：**28/28 测试通过**，CSV 全量往返 **0 差异**

---

## 0. 30 秒速览

| 项 | 内容 |
|---|---|
| 项目 | WvsC —— 扑克牌构筑 Roguelike（单人） |
| 引擎 | Godot **4.7.2**（GL Compatibility），纯 GDScript |
| 根目录 | `D:\Creation\WvsC` |
| 数据驱动 | 策划只改 CSV（`Design/Tables/`），工具生成 `.tres` 与注册表 |
| 当前规模 | 61 卡牌 / 35 技能 / 11 状态 / 1 商店 / 22 张塔罗 / 28 个测试场景 |

**接手三步：**

1. 跑全量测试，确认 28/28 通过（命令见 §1.2）
2. 跑 `import all --dry`，确认 0 新增 / 0 修改 / 0 删除
3. 先读 `Demo1.6.md` 的架构/效果系统，再读本文的 1.7 变更

**三条铁律（不变）：**

1. **不要手改 `.tres`**（塔罗节点等手写资源除外）——下次导入会被 CSV 覆盖
2. **不要删 `Design/.gdignore`**
3. **CSV 必须存 UTF-8**

---

## 1. 快速上手

### 1.1 环境

- Windows + PowerShell 5.1
- Godot 4.7.2（steam 版）
- 无第三方运行时依赖；CSV 工具是项目内插件 `addons/csv_tres/`

### 1.2 命令速查

```powershell
$GD = "D:\En\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"

# 跑全部测试（28 个）
$tests = Get-ChildItem "D:\Creation\WvsC\tests" -Filter "test_*.tscn" | % BaseName | Sort-Object
foreach ($t in $tests) {
  $out = & $GD --headless --path "D:\Creation\WvsC" --quit-after 3000 "res://tests/$t.tscn" 2>&1 | Out-String
  if ($out -match "ALL PASS") { "[PASS] $t" } else { "[FAIL] $t" }
}

# CSV → .tres（先预览）
& $GD --headless --path "D:\Creation\WvsC" --quit-after 3000 "res://tools/csv_cli.tscn" -- import all --dry
& $GD --headless --path "D:\Creation\WvsC" --quit-after 3000 "res://tools/csv_cli.tscn" -- import all

# .tres → CSV（会重排/补列，改表前先建基线）
& $GD --headless --path "D:\Creation\WvsC" --quit-after 3000 "res://tools/csv_cli.tscn" -- export all

# 只生成注册表
& $GD --headless --path "D:\Creation\WvsC" --quit-after 3000 "res://tools/csv_cli.tscn" -- registry

# 重出策划文档 PDF
python "D:\Creation\WvsC\tools\md2pdf.py"
```

### 1.3 1.7 新增/变化的目录

| 目录 | 职责 |
|---|---|
| `Core/Shop/` | **1.7 新增**：`shop_runtime.gd`（随机货架/购买/刷新/删卡）、`shop_pricing.gd`（稀有度定价） |
| `Data/Shops/` | 商店配置 `.tres`（由 `shops.csv` 生成） |
| `Design/Tables/shops/` | 商店 CSV |
| `Generated/shop_registry.gd` | 商店注册表 |
| `tests/test_p1_cards` / `test_skill_slots` / `test_shop_runtime` | 1.7 新增测试 |

---

## 2. 1.7 变更总览

### 2.1 卡牌（P1）

- A~10 普通牌不再程序生成，40 张全部写入 `cards.csv`，生成独立 `.tres`。
- 普通牌 id 改为可读：`spades_a` / `spades_2` … `diamonds_10`。
- `CharacterData.base_deck` → `starting_deck`：由角色显式列出开局全部牌。
- `DeckFactory.build_character_deck()` 只读 `starting_deck`，不再自动追加所有特殊牌。
- 旧存档 id 兼容：`0_1 → spades_a`、`3_10 → diamonds_10`。
- `CardData.rarity`：Common / Uncommon / Rare / Legendary。
- `CardData` 新增 `CardUI` 小号名字标签，区分同花色点数的新旧版本。
- 新增 7 张特殊牌（不进初始牌组）：铁壁、回春、聚气、预见、破甲、毒牙、血契。
- `card_special_effects.csv` 新增 `parent` / `branch`，特殊牌支持条件嵌套。
- 旧硬编码 ♠J/♥J/♥Q/♦J 改为 `passive_bonus` 效果。
- `hold` 支持 `battle_start_only`，避免牌被销毁时重复触发一次性效果。
- 详见 `Demo1.7-P1-卡牌数据地基.md`。

### 2.2 技能（P2）

- `CharacterStats.skill_slots` 成为唯一事实来源，`skills` 由它派生。
- 存档新增 `skill_slots: {slot: skill_id}`；旧存档只有 `skills` 时按槽位顺序回填。
- 新增 `set_skill_slot` / `replace_skill` / `remove_skill`。
- 控制台新增 `LearnSkill <槽位> <技能id>`（调试用）。
- 新增 10 个草案技能：迅击、壁垒、毒矛、专注、穿刺、战斗恍惚、净化、过量击杀、背水一战、同花连击。
- `Skill` 新增 `slot` 字段：商店购买时确定顶替哪个槽位。
- 详见 `Demo1.7-P2-技能槽位与草案技能.md`。

### 2.3 商店（P3）

- 新增 `Design/Tables/shops/shops.csv` → `Data/Shops/*.tres`。
- `ShopRuntime`：按稀有度权重随机生成卡牌/技能、购买、刷新、删卡、`to_dict/restore`。
- 卡池排除大小王；默认排除 A~10 普通牌。
- 技能商品带固定 `slot`，购买后**直接顶替该槽位当前技能，不能移动槽位**。
- 每个商店最多删 **1** 张牌。
- `RunState.shop_state` 持久化货架/售罄/刷新/删卡次数；交易后自动存档。
- `campaigns.starting_gold = 20`；战斗节点 `rewards_gold=0` 时回退到 `BattleConfig` 随机金币。
- 详见 `Demo1.7-P3-商店系统.md`。

---

## 3. 当前数据规模

| 表 | 数量 |
|---|---|
| `cards.csv` | **61**（40 普通 + 12 旧 JQK + 2 大小王 + 7 新特殊牌） |
| `skills.csv` | **35**（10 绑定 + 25 未绑定/草案） |
| `statuses.csv` | 11 |
| `shops.csv` | 1（hermit_shop） |
| `battles.csv` | 4 |
| 塔罗 stage1 | 22 张 |
| 测试场景 | **28** |

梅林初始牌组：40 普通 + 12 旧 JQK = **52 张**；7 张新特殊牌 P1/P2/P3 阶段通过商店获得（P3 已可用）。

---

## 4. 关键不变量（1.7 版）

1. **`skill_slots` 是技能唯一事实来源**；`skills` 只是派生展示/旧存档兼容。
2. **技能必须绑定槽位才能被 SkillResolver 使用**；`add_skill()` 已弃用。
3. **商店技能固定顶替 `Skill.slot`**；不要给商店加“移动槽位”能力。
4. **每个商店最多删 1 张牌**（`max_removes=1`）。
5. **初始牌组由角色 `starting_deck` 决定**；新增卡牌不会自动进牌组。
6. **`hold` 会在每次牌被销毁后重算**；一次性效果必须加 `battle_start_only`。
7. **`heal` = 从弃牌堆回收牌，不是回 HP**；玩家侧 `caster_hp` 条件永远等于最大值。
8. **`card_special_effects` 的 `parent/branch` 只用于该子表**；`skill_effects` 仍用 `parent/slot`。
9. **改 CSV 前先 `export all` 建基线**；`import all --dry` 必须 0 差异。
10. **商店状态写入 `RunState.shop_state`**；离开商店时清空并保存。

---

## 5. 测试

### 5.1 状态

**28/28 全部通过**（2026-11 验证）。

1.7 新增：

- `test_p1_cards`：初始 52 张 / 旧 id 兼容 / 7 新卡 / 条件嵌套 / `passive_bonus` / `battle_start_only` / CardUI 名字 / 定价区间。
- `test_skill_slots`：槽位存档、`set/replace/remove`、旧存档回填、10 草案技能、`LearnSkill`。
- `test_shop_runtime`：随机货架、同种子确定性、买卡、买技能固定槽位、刷新、每店删 1 次、`shop_state`、初始金币、UI 冒烟。

### 5.2 常用验证

```powershell
& $GD --headless --path "D:\Creation\WvsC" --quit-after 3000 "res://tests/test_p1_cards.tscn"
& $GD --headless --path "D:\Creation\WvsC" --quit-after 3000 "res://tests/test_skill_slots.tscn"
& $GD --headless --path "D:\Creation\WvsC" --quit-after 3000 "res://tests/test_shop_runtime.tscn"
```

---

## 6. 已知限制与坑

| 项 | 说明 |
|---|---|
| 玩家 HP | `LifeComponent.current_hp` 不随战斗受伤下降；不要用 `caster_hp` 做条件 |
| `heal` | 回收弃牌堆，不是回血 |
| 商店卡池 | 排除大小王；默认排除 A~10 |
| 商店技能池 | 只包含有 `slot` 的技能；`single_slash` 没有槽位，不会出现 |
| 商店 UI | 运行时动态列表，无卡面/悬停详情 |
| 遗物系统 | **暂不计划实现**；商店不含遗物 |
| 战斗奖励 UI | 仍然没有选择界面，金币自动发放 |
| 塔罗文件名 | 文件名 ≠ `card_id`；不要删除 `card_hermit.tres` 这类原文件 |
| `DeckFactory` | 怪物牌堆仍程序生成 A~K，不表化、不存档 |
| 7 张新卡 | 已进商店池，但不在梅林初始牌组 |

---

## 7. 下一步建议

1. **实机跑一遍**：新周目 → 初始 20 金币 → 隐者商店 → 买卡/买技能/删卡/刷新 → 存档/读档。
2. **商店平衡**：观察金币收入（战斗 5~30）与价格（4~24）/刷新费用是否匹配。
3. **战斗奖励 UI**：如果要做“选卡/选金币”，可复用 `ChoiceService`。
4. **商店 UI 增强**：卡面、悬停描述、售罄灰显、购买确认。
5. **内容扩充**：继续用 `cards.csv` / `skills.csv` 加卡和技能；新增技能记得填 `slot`。
6. **遗物系统**：暂不计划；如果要做，需要先设计挂载流程（目前 `relics` 只是 id 数组）。
7. **文档**：`Demo1.5.md` 已过时；`Demo1.6.md` 的 P1/P2/P3 细节由本文与三份 P 文档补充。
