# CSV 配置工具 — 策划操作指南

> 项目：WvsC（扑克牌构筑 Roguelike）
> 适用：Godot 4.7 · `addons/csv_tres/`
> 读者：策划（不需要写代码，只需要会改表格）

---

## 一、这个工具是干什么的

游戏里所有数值内容（怪物、技能、状态、卡牌、战斗、剧本、角色、塔罗牌）都存成 Godot 的 `.tres` 资源。
直接手改 `.tres` 容易出错：字段名写错、引用路径断掉、格式坏掉，而且无法批量对比。

这个工具让你**只改 CSV 表格**：

```
CSV（策划编辑）  ──导入──▶  .tres（游戏读取）  ──▶  自动生成注册表
     ▲                                                    │
     └────────────────── 导出（反向同步）◀─────────────────┘
```

- **CSV 是唯一事实来源**：改内容只改 CSV，`.tres` 由工具生成。
- **双向**：也能把现有 `.tres` 反向导出成 CSV（首次接入 / 校验用）。
- **自动注册表**：导入后自动生成 `res://Generated/*.gd`，游戏代码通过它按 id 查资源，不用手写 preload。

---

## 二、怎么用

### 2.1 编辑器里（推荐，日常改表用这个）

1. 把 `addons/csv_tres/` 整个文件夹拷进项目的 `addons/` 目录。
2. Godot 菜单 **项目 → 项目设置 → 插件**，找到 **CSV ↔ TRES**，勾选「启用」。
3. 编辑器底部会出现一个 **「CSV ↔ TRES」** 面板：

| 控件 | 作用 |
|---|---|
| `CSV 目录` | 表格根目录，默认 `res://Design/Tables/`，一般不用改 |
| `Dry-run（只预览不写盘）` | 勾上后只统计「新增/修改/未变/删除」，不真正写 `.tres`。**改完表先勾它跑一遍** |
| `导出 .tres → CSV` | 把 `.tres` 反向写成 CSV（会覆盖 CSV！首次接入用） |
| `导入 CSV → .tres` | 把 CSV 写回 `.tres`，成功后**自动生成注册表** |
| `生成注册表` | 单独重跑注册表生成（`res://Generated/`） |

面板下方是日志区，会逐表显示 `新增 N / 修改 N / 未变 N / 删除 N`，以及校验错误。

### 2.2 命令行（批量 / CI / 不装插件）

```bash
# 导出全部 .tres → CSV
godot --headless --path . res://tools/csv_cli.tscn -- export all

# 只导出一张表
godot --headless --path . res://tools/csv_cli.tscn -- export skills

# 导入（先 dry-run 预览）
godot --headless --path . res://tools/csv_cli.tscn -- import all --dry
godot --headless --path . res://tools/csv_cli.tscn -- import all

# 只生成注册表
godot --headless --path . res://tools/csv_cli.tscn -- registry
```

| 参数 | 说明 |
|---|---|
| `export` / `import` / `registry` | 命令 |
| `all` 或表名 | 目标；表名见 §三 |
| `--dry` | 只预览，不写盘（仅 `import`） |
| `--tables <目录>` | 指定 CSV 根目录（默认 `res://Design/Tables/`） |

退出码：`0` = 成功，`1` = 校验失败 / 未知命令。CI 里可直接用退出码判定。

### 2.3 推荐的日常流程

```
1. 改 CSV
2. import all --dry      ← 看「修改」条数是否符合预期
3. import all            ← 真正写入 .tres（并自动生成注册表）
4. 打开 Godot 跑一遍相关测试 / 进游戏看效果
```

### 2.4 三条铁律

1. **不要手改 `.tres`**：下次导入会被 CSV 覆盖，白改。
2. **不要删 `Design/.gdignore`**：它阻止 Godot 把 CSV 当翻译文件导入，删了会报一堆无关错误。
3. **CSV 必须保存为 UTF-8**：Excel 另存为「CSV UTF-8」；存成 GBK 会导致中文乱码。

---

## 三、目录结构

```
Design/
├── .gdignore                 ← 必须保留
└── Tables/                   ← 全部 CSV
    ├── enemies/enemies.csv
    ├── enemy_skills/enemy_skills.csv + enemy_skill_effects.csv
    ├── skills/skills.csv + skill_effects.csv
    ├── statuses/statuses.csv + status_triggers.csv
    │            + status_trigger_effects.csv
    │            + status_apply_effects.csv + status_remove_effects.csv
    ├── battles/battles.csv
    ├── cards/cards.csv + card_special.csv + card_special_effects.csv
    ├── campaigns/campaigns.csv + campaign_stages.csv
    ├── characters/characters.csv + character_skills.csv
    └── tarot/
        ├── hidden/cards.csv + card_effect.csv          ← 共享隐藏牌（各关之外）
        └── stage1_abyss_whispers/
            ├── cards.csv + card_effect.csv
            ├── deck.csv
            ├── deck_constraints.csv
            └── deck_effect.csv
```

CSV 落到 `.tres` 的位置：

| 表 | 目标目录 |
|---|---|
| 怪物 / 怪物技能 | `Data/Enemies/` / `Data/EnemySkills/` |
| 玩家技能 | `Data/Skills/` |
| 状态 | `Data/Statuses/` |
| 战斗 | `Data/Battles/` |
| 卡牌 | `Data/Cards/` |
| 剧本 | `Data/Campaigns/` |
| 角色 | `Data/`（文件名 = 角色 id，如 `Data/merlin.tres`） |
| 塔罗关卡 | `Data/Tarot/<关卡>/` |
| 共享隐藏塔罗 | `Data/Tarot/hidden/cards/`、`Data/Tarot/hidden/nodes/` |

---

## 四、通用写法

### 4.1 主键与文件名

每张主表的第一列是主键（`id` / `battle_id` / `campaign_id` / `card_id` / `deck_id`）。
**主键同时决定 `.tres` 文件名**，例如 `skills.csv` 里 `id=culling_blade` → `Data/Skills/culling_blade.tres`。

- 主键**不能重复**，也不能为空。
- 改主键 = 生成新文件 + 删除旧文件（工具会自动把旧文件标记为「删除」）。
- 除非你确实要重命名资源，**不要改主键**。

### 4.2 引用列（指向另一个资源）

表格里凡是「填另一个表的 id」的列，都写成 id，不要写路径：

| 列 | 填什么 |
|---|---|
| `enemies.skills` | 多个怪物技能 id，用竖线分隔：`claw\|bite` |
| `battles.enemies` | 多个怪物 id |
| `battles.card_reward_pool` | 多个卡牌 id |
| `characters.big_joker` / `little_joker` | 卡牌 id |
| `characters.starting_deck` | 卡牌 id 列表（这个角色开局的全部牌，含普通牌与特殊牌） |
| `character_skills.skill` | 技能 id |
| `skills.effects` 子表里的 `status` | 状态 id |
| 塔罗 `entry_node_id` / 节点分支目标 | 全局节点 id（`tarot/<关卡>/<type>_nodes.csv`） |

工具会按目录去找对应 `.tres`；**找不到会直接报校验错误**，不会静默跳过。

### 4.3 路径列

贴图等资源填**完整 `res://` 路径**，例如 `res://Art/Tarot/13_Death.png`。
留空表示用默认值。

### 4.4 JSON 兜底列（`extra_params`）

不常用的参数写在这一列的 JSON 里，例如：

```json
{"self_target": true}
{"condition": "target_hp <= 10", "amount": 5}
```

注意：

- 必须用**双引号**，不能写单引号、不能有尾逗号。
- 整格 JSON 不能换行。
- 没有额外参数就**留空**，不要写 `{}`。

### 4.5 枚举怎么写

枚举填**英文名**，可以带空格，大小写都可以（工具会归一化）。例如：

| 列 | 可填 |
|---|---|
| `pattern_type` | `Invalid` / `Single` / `Pair` / `Three Of A Kind` / `Straight` / `Flush` / `Full House` / `Four Of A Kind` |
| `target_type` | `None` / `Self` / `Player` / `Single Enemy` / `All Enemies` |
| `rarity` | `Common` / `Uncommon` / `Rare` / `Legendary` |
| `suit` | `Spade` / `Heart` / `Club` / `Diamond` |
| `card_type` | `Normal` / `Passive Hold` / `Passive Trigger` / `Active` / `Big Joker` / `Small Joker` |
| `stack_behavior` | `Refresh` / `Stack` |
| `disposition` | `Positive` / `Negative` / `Neutral` |
| `damage_interaction` | `None` / `Weakness` / `Resistance` / `Immunity` |
| `battle_type` | `Normal` / `Elite` / `Boss` / `Event` |
| `layout_mode` | `Auto` / `Custom` |
| `trigger_type` | `Periodic` / `Reactive` / `Manual` |
| `damage_type` | 留空或 `physical` = `slash`；可写 `slash` / `pierce` / `blunt` / `burn` / `freeze` / `poison` / `force` / `psychic` / `radiant` / `necrotic` |
| 塔罗 `card_type` | `Node` / `Effect` |

### 4.6 布尔与空值

- 布尔写 `TRUE` / `FALSE`。
- 列表写 `a|b|c`（竖线分隔，不要空格）。
- 数字留空 = 用默认值；文本留空 = 空字符串。

---

## 五、表详解

### 5.1 怪物 `enemies.csv`

一行一只怪物。

| 列 | 含义 |
|---|---|
| `id` | 怪物 id（也是文件名） |
| `enemy_name` | 显示名 |
| `max_hp` | 最大生命 |
| `might` | 威势（每回合基础攻击力） |
| `skills` | 该怪物会的技能 id 列表（`enemy_skills.csv` 的 id，竖线分隔） |
| `description` | 描述 |
| `time_bar_start` | 时间条初始值 |
| `time_bar_tick` | 每回合时间条增长 |
| `time_bar_skill_id` | 时间条填满时释放的技能 id |
| `has_phase_two` | 是否有二阶段（`TRUE`/`FALSE`） |
| `phase_two_hp_ratio` | 进入二阶段的血量比例（如 `0.5`） |
| `phase_two_time_bar_growth` | 二阶段时间条增长 |

**子表 `enemy_skill_effects.csv`**：列同 §5.2 的效果子表（`skill_id, order, effect, amount, stacks, damage_type, status, extra_params`）。

### 5.2 怪物技能 `enemy_skills.csv` + `enemy_skill_effects.csv`

**主表**

| 列 | 含义 |
|---|---|
| `id` | 技能 id（也是文件名） |
| `priority` | 优先级：数值越大越先尝试凑这个牌型（复杂牌型配高优先级） |
| `skill_name` | 显示名 |
| `description` | 描述 |
| `pattern_type` | 要凑的牌型；`Invalid` = 触发型（不靠牌型，如时间条技能） |
| `target_type` | 目标：通常是 `Player`（打玩家）或 `Self` |
| `rarity` | 稀有度（展示用） |
| `allowed_suits` | 仅单张技能生效：允许花色，如 `SPADE\|CLUB`；留空 = 任意 |

**子表 `enemy_skill_effects.csv`**（一行一个效果，按 `order` 依次执行）

| 列 | 含义 |
|---|---|
| `skill_id` | 属于哪个技能 |
| `order` | 执行顺序：1、2、3… |
| `effect` | 效果别名（见 §六） |
| `amount` | 数值（伤害 / 治疗 / 护甲 / 抽牌数…） |
| `stacks` | 层数（施加状态用） |
| `damage_type` | 伤害类型；留空 = 物理（吃护甲/易伤） |
| `status` | 若效果是「施加状态」，填状态 id |
| `extra_params` | 其它参数的 JSON，没有就留空 |

### 5.3 玩家技能 `skills.csv` + `skill_effects.csv`

> 和怪物技能结构一样，但**没有 `priority`**。
> 角色初始绑定仍在角色子表 `character_skills.csv`（见 §5.8）；`skills.csv` 的 `slot` 只表示“这个技能天然对应哪个槽位”，商店购买时用它决定顶替哪个槽位。

**主表 `skills.csv`**

| 列 | 含义 |
|---|---|
| `id` | 技能 id（也是文件名） |
| `skill_name` / `description` | 显示名 / 描述 |
| `pattern_type` | 打出的牌型 |
| `target_type` | 目标（`Self` / `Single Enemy` / `All Enemies`…） |
| `rarity` | 稀有度 |
| `slot` | 技能天然对应的槽位：`PAIR` / `STRAIGHT` / `FLUSH` / `THREE_OF_A_KIND` / `FULL_HOUSE` / `FOUR_OF_A_KIND` / `SPADE` / `HEART` / `CLUB` / `DIAMOND`。留空时由 `pattern_type` 推导；`Single` 技能必须显式填花色槽位 |

**子表 `skill_effects.csv`**

列：`skill_id, order, parent, slot, effect, amount, stacks, damage_type, status, extra_params`

比怪物技能子表多了 **`parent`** 和 **`slot`** 两列，用来表达**控制流嵌套**（见 §6.4）。

> 一个技能可以被多个角色复用。想让某角色「打出对子就用它」，去 `character_skills.csv` 加一行：`角色id, 顺序, PAIR, 技能id`。

### 5.4 状态 `statuses.csv` + 触发器/效果子表

**主表**

| 列 | 含义 |
|---|---|
| `id` | 状态 id |
| `status_name` / `description` | 显示名 / 描述 |
| `max_stacks` | 最大层数（叠加会钳制） |
| `stack_behavior` | 重复施加时：`Refresh`（只刷新持续时间）/ `Stack`（叠层并刷新） |
| `stack_aggregation` | 同名多实例取值：`Sum`（求和）/ `Max`（取最高）/ `Unique`（只判断存在） |
| `disposition` | 倾向：`Positive` / `Negative` / `Neutral` |
| `dispellable` | 是否可被驱散 |
| `flat_damage_reduction` | 每层减免的伤害值 |
| `damage_interaction` | `None` / `Weakness` / `Resistance` / `Immunity` |
| `damage_type_id` | 默认交互伤害类型；实际施加时可由 `apply_status` 的 `damage_type` 覆盖 |
| `tick_decay` | 每次周期触发后层数衰减量（中毒 = 1） |
| `decays_caster_turn` | 是否在释放者回合开始时 -1 层 |
| `extra_discard_on_skill` | 持有者打出技能时额外随机弃 1 张手牌；层数不增加次数 |
| `extra_discard_on_attacked` | 持有者受到攻击时额外随机弃 1 张手牌；层数不增加次数 |

弱点 / 抗力 / 免疫只保留 3 个通用状态，伤害类型在施加时绑定：

| 状态 | `damage_interaction` | `stack_aggregation` | 倾向 |
|---|---|---|---|
| `weakness` | `Weakness` | `Max` | 负面 |
| `resistance` | `Resistance` | `Max` | 正面 |
| `immunity` | `Immunity` | `Unique` | 正面 |

- `weakness` 5 层 + `damage_type=burn` = 灼烧弱点 5：受到灼烧伤害 **+5**。
- `resistance` 5 层 + `damage_type=poison` = 毒素抗力 5：受到毒素伤害 **-5**，最低 0。
- `immunity` + `damage_type=force` = 力场免疫：无视力场伤害。
- 同一个通用状态可以同时存在不同伤害类型的实例，互不影响。
- 多个同类弱点/抗力按 `Max` 取最高；多个免疫按 `Unique` 只判断存在，不叠层。
- 持续时间由效果参数 `duration` 控制：`-1` = 常驻，`3` = 携带者 3 个回合。常驻状态（J 牌持有效果）通常不填或填 `-1`。

**子表 `status_triggers.csv`**（一个状态可以有多个触发器）

| 列 | 含义 |
|---|---|
| `status_id` | 属于哪个状态 |
| `order` | 触发器顺序 |
| `trigger_type` | `Periodic`（按事件周期）/ `Reactive`（监听信号）/ `Manual`（代码手动调） |
| `event_name` | `Periodic` 用：事件名，如 `turn_start`、`draw_phase` |
| `signal_name` | `Reactive` 用：信号名，如 `damage_dealt`、`heal_applied` |
| `trigger_id` | `Manual` 用：手动触发 id，如 `detonate` |
| `min_stacks` | 当前层数低于此值时不触发 |

**子表 `status_trigger_effects.csv`**（触发器触发后执行的效果）

列：`status_id, trigger_order, order, effect, amount, stacks, damage_type, status, extra_params`

> `trigger_order` 关联 `status_triggers.order`，`order` 是效果内部顺序。

**子表 `status_apply_effects.csv` / `status_remove_effects.csv`**（状态被施加 / 移除时执行的效果）

列同上（不含 `trigger_order`）。

### 5.5 战斗 `battles.csv`

一行一场战斗。

| 列 | 含义 |
|---|---|
| `battle_id` | 战斗 id |
| `battle_type` | `Normal` / `Elite` / `Boss` / `Event` |
| `display_name` / `description` | 显示名 / 描述 |
| `enemies` | 参战怪物 id 列表（竖线分隔，顺序即站位顺序） |
| `action_order` | 敌人行动顺序（如 `0,1,0`；留空 = 按列表顺序） |
| `layout_mode` | `Auto`（自动五点位）/ `Custom`（用 `custom_positions`） |
| `custom_positions` | 自定义站位（JSON 数组） |
| `background_texture` | 背景图路径 |
| `can_flee` | 是否允许逃跑 |
| `special_rules` | 特殊规则（JSON） |
| `gold_reward_min` / `gold_reward_max` | 金币奖励区间 |
| `drops_relic` | 是否掉遗物 |
| `card_reward_pool` | 卡牌奖励池（卡牌 id 列表） |
| `required_flags` / `victory_flags` | 进入 / 胜利后设置的标记（JSON） |
| `pre_battle_dialogue_id` / `post_battle_dialogue_id` | 战前 / 战后对话 id |

### 5.6 卡牌 `cards.csv` + `card_special.csv` + `card_special_effects.csv`

**主表**

| 列 | 含义 |
|---|---|
| `id` | 卡牌 id（也是文件名）。普通牌用可读 id：`spades_a` / `spades_2` … `diamonds_10`；特殊牌沿用 `clubs_j` 等 |
| `suit` | `Spade` / `Heart` / `Club` / `Diamond` |
| `rank` | 点数 1~13 |
| `cost` | 费用（当前未使用，保留） |
| `card_type` | `Normal` / `Passive Hold` / `Passive Trigger` / `Active` / `Big Joker` / `Small Joker` |
| `display_name` / `description` | 显示名 / 描述 |
| `art` | 卡面图路径 |
| `tags` | 标签（竖线分隔） |
| `special_skill_id` | 关联的特殊技能 id（可空） |
| `rarity` | `Common` / `Uncommon` / `Rare` / `Legendary`；商店按稀有度定价（5±1 / 8±2 / 12±3 / 20±4） |

> 普通牌 A~10 现在也在这张表里（40 行），不再由程序生成。角色的初始牌组由 `characters.csv` 的 `starting_deck` 决定。

**子表 `card_special.csv`**（JQK 特殊行为）

| 列 | 含义 |
|---|---|
| `card_id` | 属于哪张牌 |
| `order` | 顺序 |
| `trigger_timing` | 触发时机，如 `After Pattern` |
| `active_choice_title` | 主动二选一弹窗标题 |
| `active_label` / `normal_label` | 两个选项的文案 |

**子表 `card_special_effects.csv`**（特殊行为的效果）

列：`card_id, order, slot, parent, branch, effect, amount, stacks, damage_type, status, extra_params`

- `slot`：`hold` / `trigger` / `active`，表示这套效果属于哪个钩子。
- `parent`：父效果的 `order`（留空 = 顶层）。
- `branch`：条件/循环的分支名（`if_true` / `if_false` / `body` / `seq`），留空 = 顶层。
- 例：♥K 血契的 `conditional` 在 `order=1`，两个分支行写 `parent=1` + `branch=if_true/if_false`。

> `slot` = `hold` / `trigger` / `active`，对应三种特殊行为序列。

### 5.7 剧本 `campaigns.csv` + `campaign_stages.csv`

**主表**

| 列 | 含义 |
|---|---|
| `campaign_id` | 剧本 id |
| `display_name` / `description` | 显示名 / 描述 |
| `start_stage_id` | 起始关卡 id（可空 = 用第一个关卡） |
| `character_data` | 使用哪个角色（`characters.csv` 的 id） |
| `starting_gold` | 初始金币 |
| `max_deck_size` | 卡组上限 |

**子表 `campaign_stages.csv`**（关卡顺序）

| 列 | 含义 |
|---|---|
| `campaign_id` | 属于哪个剧本 |
| `order` | 第几关 |
| `stage_id` | 关卡 id |
| `display_name` / `description` | 显示名 / 描述 |
| `deck_path` | 该关塔罗牌堆的 `.tres` 路径 |

### 5.8 角色 `characters.csv` + `character_skills.csv`

> 一行一个可玩角色（目前只有梅林）。

**主表**

| 列 | 含义 |
|---|---|
| `id` | 角色 id（也是文件名，如 `merlin` → `Data/merlin.tres`） |
| `display_name` | 名字 |
| `base_hp` | 初始/最大生命 |
| `big_joker` / `little_joker` | 大王/小王（`cards.csv` 的 id） |
| `starting_deck` | 初始牌组：列出该角色开局的所有卡牌 id（竖线分隔）。普通牌 A~10 与特殊牌都要显式列出；不再自动生成或自动追加 |
| `base_cards_per_turn` | 每回合抽牌数 |
| `base_max_hand_size` | 手牌上限 |
| `initial_hand_size` | 首回合抽牌量 |
| `discard_retain` | 弃牌保留数：弃牌阶段的有效手牌上限 = `base_max_hand_size + discard_retain` |
| `base_gold` | 初始金币 |

**子表 `character_skills.csv`**（角色初始技能：一行一个「槽位 → 技能」）

| 列 | 含义 |
|---|---|
| `character_id` | 属于哪个角色 |
| `order` | 顺序（仅用于稳定导出） |
| `slot` | 槽位：牌型枚举名（`PAIR`/`THREE_OF_A_KIND`/`STRAIGHT`/`FLUSH`/`FULL_HOUSE`/`FOUR_OF_A_KIND`）或花色枚举名（`SPADE`/`HEART`/`CLUB`/`DIAMOND`） |
| `skill` | 技能 id（`skills.csv` 的 id） |

> 槽位**互斥**：一个角色一个槽位只能挂一个技能；没填的槽位 = 该牌型/花色没有技能。
> 做新角色：`characters.csv` 加一行 + `character_skills.csv` 配好槽位即可，技能可以复用别人的。

### 5.9 塔罗牌（**每关一套**）`<关卡>/cards.csv` + `card_effect.csv`

> 一幕（一关）一套表。例如第一关：`tarot/stage1_abyss_whispers/cards.csv`。
> 新增一关：在 `Data/Tarot/` 下建 `<新关>/cards/` 和 `<新关>/nodes/`，导出后会自动出现该关的表。

**主表 `<关>/cards.csv`**

| 列 | 含义 |
|---|---|
| `card_id` | 塔罗牌 id（也是文件名） |
| `card_type` | `Node`（选中进入节点）/ `Effect`（选中当场结算效果） |
| `display_name` / `description` | 显示名 / 描述 |
| `major_arcana_index` | 大阿尔卡那编号 0~21（决定用哪张美术；-1 = 自定义） |
| `art_texture` / `back_texture` | 正面图 / 背面图路径（留空 = 默认） |
| `entry_node_id` | `Node` 类牌选中后进入的起始节点 id |
| `is_stage_start` / `is_stage_end` / `is_story` | 是否关卡起点 / 终点 / 剧情牌 |
| `tags` | 标签（竖线分隔，如 `battle\|elite`） |
| 节点 | 不再写在卡牌表；在 `tarot/<关卡>/<type>_nodes.csv`，用 `entry_node_id` 指向入口 |

**子表 `<关>/card_effect.csv`**（`Effect` 类牌的结算效果）

| 列 | 含义 |
|---|---|
| `card_id` | 属于哪张牌 |
| `order` | 顺序 |
| `effect_type` | 效果类型标识 |
| `params` | 参数（JSON） |
| `adds_to_path` | 是否加入路径 |
| `description` | 展示用描述 |

**`<关>/deck.csv`**（牌堆本体）

| 列 | 含义 |
|---|---|
| `deck_id` | 牌堆 id |
| `display_name` / `description` | 显示名 / 描述 |
| `cards` | 本关主牌池（卡牌 id 列表） |
| `hidden_cards` | 本关专属隐藏牌（一般留空，共享隐藏牌见 §5.10） |

**子表 `<关>/deck_constraints.csv`**（顺序约束）

`deck_id, order, before, after`：`before` 必须排在 `after` 之前。

**子表 `<关>/deck_effect.csv`**（关末结算）

列：`deck_id, order, gold_change, heal_amount, damage_amount, add_cards, discard_from_draw, destroy_random_cards, set_flags, add_modifiers, add_pre_battle_statuses`

### 5.10 共享隐藏塔罗 `tarot/hidden/cards.csv` + `card_effect.csv`

> 各关之外、可被任意关卡引用的独立事件牌。**可重复插入**，不会因为用了一次就从池里消失。

列与 §5.9 主表完全相同。区别：

- 存放位置是 `Data/Tarot/hidden/cards/`，节点在 `Data/Tarot/hidden/nodes/`。
- 通过 `RunConfig.special_tarot_pool` 加载（`Generated/tarot_hidden_registry.gd`）。
- 关卡里的效果/事件可以按 `card_id` 或 `tags`（如 `hidden`）取用。

### 5.11 商店 `shops.csv`

> 每行一个商店配置，导入到 `Data/Shops/<id>.tres`，由 `ShopNode.shop_data` 引用。

| 列 | 含义 |
|---|---|
| `id` | 商店 id（也是 `.tres` 文件名） |
| `display_name` | 显示名 |
| `card_offer_count` | 卡牌商品数量 |
| `skill_offer_count` | 技能商品数量 |
| `include_normal_cards` | 是否允许 A~10 普通牌进卡池 |
| `card_rarity_weights` | 卡牌稀有度权重，格式 `Common:50\|Uncommon:35\|Rare:13\|Legendary:2` |
| `skill_rarity_weights` | 技能稀有度权重，格式 `Common:60\|Uncommon:30\|Rare:10` |
| `sale_chance` | 每件商品打折概率（0~1） |
| `sale_ratio` | 打折力度（0.5 = 半价） |
| `reroll_cost` | 刷新基础费用 |
| `reroll_growth` | 每次刷新涨价 |
| `max_rerolls` | 最大刷新次数（-1 = 无限） |
| `remove_enabled` | 是否启用删卡 |
| `remove_cost` | 删卡基础费用 |
| `remove_growth` | 每次删卡涨价 |
| `max_removes` | 最大删卡次数（-1 = 无限） |

生成规则：

- 卡池排除大小王；`include_normal_cards=false` 时排除 A~10 普通牌。
- 技能池为 `skills.csv` 中 `slot` 非空、或可由 `pattern_type` 推导出槽位的技能。
- 价格按 `CardData.rarity` / `Skill.rarity` 从 `ShopPricing` 取：Common 5±1 / Uncommon 8±2 / Rare 12±3 / Legendary 20±4。
- 技能购买会直接顶替该技能 `slot` 对应的当前技能；玩家不能把技能移到别的槽位。

### 5.12 天气 / 场地 `environments.csv` + 触发器

> 同时只有 1 个天气 + 1 个场地；默认是 **宁静**（`serenity`）和 **虚空**（`void`）。其他环境自然结束后回到默认。

**主表**

| 列 | 含义 |
|---|---|
| `id` | 环境 id（也是 `.tres` 文件名） |
| `kind` | `Weather` / `Field` |
| `display_name` | 显示名 |
| `description` | 描述 |
| `icon` | 图标路径（可空） |
| `default_duration` | 默认持续；-1 = 无限 |
| `is_default` | 是否常态（宁静 / 虚空） |
| `modifiers` | JSON 数值修正 |

`modifiers` 支持：

```json
{
  "damage_multiplier_by_type": {"poison": 1.5, "burn": 0.5},
  "heal_bonus": 1,
  "block_bonus": 2,
  "draw_bonus": 1,
  "status_stacks_bonus": 1
}
```

**触发器子表**

```text
environments/environment_triggers.csv          # environment_id, order, event, condition
environments/environment_trigger_effects.csv   # environment_id, trigger_order, parent, slot, effect...
```

`event` 可填：

```text
ROUND_START / ROUND_END
CARD_PLAYED / SKILL_USED
DAMAGE_DEALT / DAMAGE_TAKEN
ENVIRONMENT_APPLIED / ENVIRONMENT_EXPIRED / ENVIRONMENT_REVERTED
```

计时：

- 战斗内：完整一轮（玩家回合 + 敌方回合）-1。
- 战斗外：每翻出 1 张塔罗牌 -1。
- 默认环境不 tick。

---

## 六、效果参数

### 6.1 效果别名表（`effect` 列可填的值）

| 别名 | 作用 | 常用参数 |
|---|---|---|
| `damage` | 造成伤害 | `amount`、`damage_type` |
| `dot` | 持续伤害 | `amount`、`damage_type` |
| `player_damage` | 对玩家造成伤害 | `amount` |
| `heal` | 治疗 | `amount` |
| `block` | 获得护甲 | `amount` |
| `strip_block` | 清除护甲 | — |
| `draw` | 抽牌 | `amount` |
| `buff_draw` | 本回合摸牌数 +N | `amount` |
| `apply_status` | 施加状态 | `stacks`、`status`、`damage_type`、`duration` |
| `cleanse` | 驱散负面状态 | `amount`（数量） |
| `corruption` | 腐蚀卡牌 | `amount` |
| `cycle` | 洗牌 / 循环牌堆 | `amount` |
| `scry` | 检视牌堆顶 | `amount` |
| `discard` | 弃牌 | `amount` |
| `discard_cards` | 弃指定数量的手牌 | `amount` |
| `discard_from_draw` | 从抽牌堆弃牌 | `amount` |
| `destroy_from_discard` | 销毁弃牌堆的牌 | `amount` |
| `destroy_selected` | 销毁选中的牌 | — |
| `execute` | **即死**（无视护甲与闪避） | — |
| `sequence` | 顺序执行一组效果 | 见 §6.4 |
| `conditional` | 条件分支 | 见 §6.4 |
| `repeat_until` | 条件循环（while 语义，先判断后执行） | 见 §6.4 |
| `passive_bonus` | 牌库被动加成（只放在 `hold` 槽位） | `extra_params`: `bonus_damage` / `bonus_heal` / `discard_retain` |
| `set_environment` | 设置天气/场地 | `environment_id`、`duration`、`mode` |

> `heal` / `block` / `draw` 加 `extra_params.battle_start_only = true` 后，只会在战斗开始阶段执行；之后因牌被销毁而重算 hold 时会跳过。

### 6.2 通用参数列

| 列 | 说明 |
|---|---|
| `amount` | 主数值（伤害/治疗/护甲/抽牌数…） |
| `stacks` | 层数（施加状态用） |
| `damage_type` | 留空或 `physical` = `slash`；`slash` / `pierce` / `blunt` / `burn` / `freeze` / `poison` / `force` / `psychic` / `radiant` / `necrotic` |
| `status` | 状态 id（`apply_status` 必填） |
| `extra_params` | 其它参数的 JSON；`apply_status` 可用 `duration`（-1 = 常驻） |

### 6.2.1 伤害结算顺序

1. **加算区**：基础伤害 + 力量 + 目标弱点 − 目标抗力 − 固定减伤（如阿瓦隆庇护）。
2. **免疫**：如果目标免疫该伤害类型，最终伤害直接为 0。
3. **乘算区**：易伤 ×1.5 → 环境/天气倍率。
4. 最后再进入护甲吸收。

> 弱点/抗力在易伤之前结算，即“先加减再乘除”。
> DoT（中毒/灼烧/冷冻）不吃力量、易伤、固定减伤，但仍吃弱点/抗力/免疫。

### 6.3 条件表达式可用的变量

`conditional` 和 `repeat_until` 的 `condition` 是一个表达式字符串（GDScript `Expression` 语法）。

**旧变量（保留兼容）**

| 变量 | 含义 |
|---|---|
| `target_hp` | 目标当前生命 |
| `target_dead` | 目标是否死亡 |
| `target_block` | 目标当前护甲 |
| `caster_hp` | 释放者当前生命 |
| `caster_dead` | 释放者是否死亡 |
| `repeat_count` | 当前循环次数（`repeat_until` 用） |

**`info` 快照（推荐）** —— 用法：`info.字段名`

| 字段 | 含义 |
|---|---|
| `target_hp` / `target_max_hp` / `target_block` / `target_dead` | 目标生命 / 上限 / 护甲 / 是否死亡 |
| `caster_hp` / `caster_max_hp` / `caster_block` / `caster_dead` | 释放者同上 |
| `enemy_count` | 存活敌人数量 |
| `lowest_enemy_hp` / `highest_enemy_hp` | 存活敌人中最低 / 最高生命（无敌人 = 0） |
| `hand_size` | 手牌数 |
| `draw_pile_size` / `discard_pile_size` / `deck_total` | 抽牌堆 / 弃牌堆 / 总牌数 |
| `gold` | 金币 |
| `turn_number` | 当前回合数 |
| `repeat_count` | 循环计数 |
| `cards_played_this_turn` / `skills_used_this_turn` | 本回合打出牌数 / 使用技能次数 |
| `cards_drawn_this_turn` / `cards_discarded_this_turn` | 本回合抽牌数 / 弃牌数（不含"打出"） |
| `damage_dealt_this_turn` / `damage_taken_this_turn` | 本回合造成 / 受到伤害 |
| `heal_this_turn` / `block_gained_this_turn` | 本回合治疗量 / 获得护甲 |
| `target_<状态id>` / `caster_<状态id>` | 状态层数，如 `target_poison`；没有该状态 = 0 |

可用的状态 id：`poison` `vulnerable` `thorns` `strength` `vigor` `divine_shield` `fraying` `pressure` `suppress` `berserk` `avalon_protection`。

**示例**

```
target_hp <= 10
target_dead
info.enemy_count >= 2
info.target_poison >= 3 and info.hand_size >= 1
info.caster_hp * 3 <= info.caster_max_hp      # 自身生命低于 1/3
info.draw_pile_size <= 3
info.cards_played_this_turn >= 3              # 本回合已打出 3 张
info.damage_taken_this_turn == 0              # 本回合未受伤
```

> "本回合"按玩家回合计数；敌人回合沿用同一回合号。

> 缺失字段一律是 `0` / `false`，不会报错。
> 但**拼错字段名**（如 `info.target_hpp`）会导致表达式执行失败、该条件按 `false` 处理——所以写条件时请对照上表。

**维度查询 `q`（按花色 / 点数 / 牌 id / 伤害类型切分）**

标量用 `info`，按维度切分用 `q`。所有方法都只统计"本回合"：

| 方法 | 含义 |
|---|---|
| `q.played_suit("spade")` | 本回合打出该花色的张数（`spade`/`heart`/`club`/`diamond`） |
| `q.played_rank(13)` | 本回合打出该点数的张数（1~13） |
| `q.played_card("jokers_big")` | 本回合打出该牌 id 的张数 |
| `q.discarded_suit("heart")` | 本回合弃掉该花色的张数（不含"打出"） |
| `q.discarded_card("spades_k")` | 本回合弃掉该牌 id 的张数（不含"打出"） |
| `q.discarded_reason("discard_phase")` | 本回合因某原因弃掉的张数 |
| `q.damage_dealt_of_type("poison")` | 本回合造成的该类型伤害（结算后） |
| `q.damage_taken_of_type("slash")` | 本回合受到的该类型伤害 |
| `q.damage_dealt_by("PlayerController")` | 本回合该来源造成的伤害 |
| `q.damage_taken_from("Enemy_0")` | 本回合来自该来源的伤害 |
| `q.skill_used("PAIR")` | 本回合使用该牌型技能的次数 |
| `q.skill_named("元素调和")` | 本回合使用该技能名的次数 |

示例：

```
q.played_suit("spade") >= 3
q.played_rank(13) >= 1
q.damage_taken_of_type("slash") == 0
q.skill_used("PAIR") >= 2
q.discarded_suit("heart") >= 2
```

### 6.4 控制流：`parent` + `slot`

控制流效果本身也是一行效果，它的子效果放在**同一张子表**里，用两列表达层级：

| 列 | 含义 |
|---|---|
| `parent` | 父效果的 `order`；顶层效果留空 |
| `slot` | 属于父效果的哪个分支 |

| 控制流 | `slot` 可填 |
|---|---|
| `conditional` | `if_true` / `if_false` |
| `sequence` | `seq` |
| `repeat_until` | `body` |

> **同一个分支写多行 = 按 `order` 依次执行**，不需要额外套一层 `sequence`。

**示例 1：淘汰之刃**（同花；目标生命 ≤ 10 则即死，否则造成 5 点伤害）

| skill_id | order | parent | slot | effect | amount | extra_params |
|---|---|---|---|---|---|---|
| culling_blade | 1 | | | conditional | | `{"condition":"target_hp <= 10"}` |
| culling_blade | 2 | 1 | if_true | execute | | |
| culling_blade | 3 | 1 | if_false | damage | 5 | |

**示例 2：真入口放多个效果**（先伤害再叠易伤）

| skill_id | order | parent | slot | effect | amount | stacks | status |
|---|---|---|---|---|---|---|---|
| judge | 1 | | | conditional | | | |
| judge | 2 | 1 | if_true | damage | 4 | | |
| judge | 3 | 1 | if_true | apply_status | | 2 | vulnerable |

**示例 3：循环（while 语义）**

| skill_id | order | parent | slot | effect | amount | extra_params |
|---|---|---|---|---|---|---|
| drain | 1 | | | repeat_until | | `{"stop_condition":"repeat_count >= 3","max_repeats":10}` |
| drain | 2 | 1 | body | damage | 2 | |
| drain | 3 | 1 | body | heal | 1 | |

`repeat_until` 参数（写在 `extra_params`）：

| 参数 | 含义 |
|---|---|
| `stop_condition` | **成立即停**（先判断后执行，可为 0 轮）；留空则只靠 `max_repeats` 终止 |
| `max_repeats` | 安全上限，默认 50 |

> 循环体在 CSV 里用 `parent` + `slot=body` 写，不需要手填 `repeat_effects`。
> `repeat_count` 是**当前循环自己的**计数，嵌套循环互不影响（从 0 开始）。
> 停止条件写错会在**导入期**报错；运行时求值失败会**立即终止**，不会空跑 `max_repeats`。

**什么时候才需要显式 `sequence`**：想让一组效果变成可复用的"命名子树"，或作为更深的嵌套节点（`sequence` 的子效果用 `parent` = sequence 的 `order`、`slot = seq`）。普通分支直接写多行即可。

> 嵌套层数上限 16 层。

### 6.5 变牌 `transform_card`

改变手牌/抽牌堆/弃牌堆/本次打出牌的点数、花色，或整张替换成另一张牌。

| 参数（`extra_params`） | 值 |
|---|---|
| `source` | `hand` / `draw` / `discard` / `any` / `played` / `enemy` / `all_enemies` |
| `pick` | `choose`（玩家选）/ `random` / `top` / `all` |
| `count` | 张数，支持 `count_expr` |
| `mode` | `set_rank` / `set_suit` / `rank_delta` / `become` / `copy_rank` |
| `rank` | `set_rank` 目标点数 1~13；越界循环 |
| `suit` | `set_suit` 目标花色（`Spade`/`Heart`/`Club`/`Diamond` 或 `choose`） |
| `delta` | `rank_delta` 增减值；越界循环 |
| `card_id` | `become` 目标卡 id；不能是大小王 |
| `ref` | `copy_rank` 参照：`hand_first_excluding_played` |
| `duration` | `until_discard` / `end_of_battle` / `until_rest` / `permanent` |

示例：

```csv
# 炼金：选 1 张手牌改成自选花色，直到进入弃牌堆
alchemy,1,,,transform_card,,,,,"{""source"":""hand"",""pick"":""choose"",""count"":1,""mode"":""set_suit"",""suit"":""choose"",""duration"":""until_discard""}"

# 调律：抽牌堆顶 1 张点数 +1，直到休息
temper,1,,,transform_card,,,,,"{""source"":""draw"",""pick"":""top"",""mode"":""rank_delta"",""delta"":1,""duration"":""until_rest""}"

# 变形术：选 1 张手牌整张变成「毒牙」，直到休息
transmute,1,,,transform_card,,,,,"{""source"":""hand"",""pick"":""choose"",""count"":1,""mode"":""become"",""card_id"":""spades_k_venomfang"",""duration"":""until_rest""}"
```

规则：

- 改点数/花色 **保留特殊能力**；`become` 才会替换能力。
- 大小王不能被变，也不能作为 `become` 目标。
- `become` 会 **清空这张牌之前的变化**。
- `source=played` 的变牌发生在牌型识别之后，**不会改变当前这次牌型**；想“变牌凑牌型”，请把效果放在主动牌/单张牌上，先打它再打牌型。
- `source=hand` / `any` 会排除本次打出的牌；`copy_rank` 的参照也会排除打出的牌。
- `until_discard` 在**下一次进入弃牌堆**时失效，战斗结束也会统一清一次。
- 休息区目前是 **高塔**、**节制** 两个节点（`StatEffect.is_rest = true`）。

---

## 七、常见错误与排查

| 现象 | 原因 | 处理 |
|---|---|---|
| `主键重复` | 同一张表里 id 写了两遍 | 删掉重复行 |
| `引用找不到` | `skills` / `enemies` / `status` 等填了不存在的 id | 检查拼写；确认目标表的 `.tres` 已存在 |
| `枚举值非法` | 写了中文或拼错（如 `SingleEnemy`） | 按 §4.5 的英文名填 |
| `JSON 解析失败` | 单引号 / 尾逗号 / 换行 | 改成合法 JSON，或先留空 |
| 改 `skills.csv`，却提示 `cards.csv` 变了 24 条 | `.tres` 与 CSV 不同步（脏数据） | **先 `export all` 生成基线，再改表、再 `import`** |
| 导入后游戏里没变化 | 忘了重新生成注册表 | 面板点「生成注册表」，或 `-- registry` |
| 中文乱码 | CSV 存成了 GBK | 另存为 UTF-8 |
| 编辑器里看不到表 | `Design/` 被 Godot 导入成翻译 | 确认 `Design/.gdignore` 存在 |

---

## 八、常见新增操作速查

| 想做什么 | 改哪里 |
|---|---|
| 加一只怪 | `enemies.csv` 加一行（`skills` 引用已有技能） |
| 加一个怪物技能 | `enemy_skills.csv` + `enemy_skill_effects.csv` |
| 加一个玩家技能 | `skills.csv` + `skill_effects.csv` |
| 让某角色能用一个技能 | `character_skills.csv` 加一行（槽位 → 技能） |
| 加一个状态 | `statuses.csv`（+ 触发器/效果子表） |
| 加一张卡 | `cards.csv`（JQK 再加 `card_special*`） |
| 加一场战斗 | `battles.csv` |
| 加一个角色 | `characters.csv` + `character_skills.csv` |
| 加一个剧本 | `campaigns.csv` + `campaign_stages.csv` |
| 加一关塔罗 | 建 `Data/Tarot/<新关>/cards|nodes/` → `export all` 自动出表 |
| 加一张共享隐藏牌 | `tarot/hidden/cards.csv` + 节点放 `Data/Tarot/hidden/nodes/` |

> 新增任何内容后，**务必重新生成注册表**，否则代码按 id 查不到新资源。
