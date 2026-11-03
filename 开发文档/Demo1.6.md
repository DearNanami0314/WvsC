# Demo 1.6 — 项目现状与交接文档

> **已被 `Demo1.7.md` 取代。** 本文保留 1.6 的架构/效果系统说明；1.7 的卡牌数据地基、技能槽位、商店系统请看 `Demo1.7.md` 与 `Demo1.7-P1/P2/P3`。

> 读者：接手本项目的开发者 / AI agent
> 版本：1.6
> 替代：`Demo1.5.md`（1.5 描述的是旧结构；两者冲突时**以本文为准**）
> 最后验证：**25/25 测试场景通过**，CSV 与 `.tres` 全量往返 **0 差异**

---

## 0. 30 秒速览

| 项 | 内容 |
|---|---|
| 项目 | WvsC —— 扑克牌构筑 Roguelike（单人） |
| 引擎 | Godot **4.7.2**（GL Compatibility），纯 GDScript |
| 根目录 | `D:\Creation\WvsC` |
| 引擎路径 | `D:\En\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe` |
| 数据驱动 | 策划只改 CSV（`Design/Tables/`），工具生成 `.tres` 与注册表 |
| 当前规模 | 25 个技能 / 27 个效果别名 / 11 张 CSV 主表 / 25 个测试场景 |

**接手三步：**

1. 跑全量测试，确认 25/25 通过（命令见 §1.2）
2. 跑 `import all --dry`，确认 0 新增 / 0 修改 / 0 删除
3. 先读 §2 架构与 §9 的坑，再动代码

**三条铁律（违反会出事）：**

1. **不要手改 `.tres`** —— 下次导入会被 CSV 覆盖
2. **不要删 `Design/.gdignore`** —— 删了 Godot 会把 CSV 当翻译文件导入
3. **CSV 必须存 UTF-8** —— GBK 会中文乱码

### 1.6 变更摘要

| 类别 | 变更 |
|---|---|
| 新增 | 查询层 `BattleQuery` / `BattleInfoQuery`；条件作用域 `info` / `q` / `vars` |
| 新增 | `BattleLog` 结构化战斗记录 + 回合结束快照 |
| 新增 | 动态参数 `amount_expr` / `stacks_expr`；效果对象 `target` |
| 新增 | 共享变量袋 `vars` + `set_var` |
| 新增 | `enemy_discard` / `enemy_draw` / `replay_last_skill` / `damage_lowest_enemy_chain` |
| 新增 | CSV 导入期条件校验（语法 / 变量 / info 字段 / q 方法） |
| 变更 | 角色技能：`player_default_slot` → `character_skills.csv` 槽位表 |
| 变更 | 塔罗隐藏牌：各关内 → 共享池 `Data/Tarot/hidden/`，可重复插入 |
| 变更 | 毒：`Refresh / max=10` → `Stack / max=999` |
| 变更 | `apply_status` 支持 `force_stack` / `ignore_max_stacks` |
| 修复 | 循环条件失败即停；嵌套循环计数隔离；`stop_condition` 校验 |
| 修复 | `block` / `apply_status` / `damage` 支持效果级目标 |
| 删除 | 全局 `player_skill_map` 注册表；`exclusive_skills` 字段 |
| 技能 | 新增 10 个测试技能（未绑定槽位，控制台可释放） |

---

## 1. 快速上手

### 1.1 环境

- Windows + PowerShell 5.1
- Godot 4.7.2（steam 版）
- 无第三方运行时依赖；CSV 工具是项目内插件 `addons/csv_tres/`

### 1.2 命令速查

```powershell
$GD = "D:\En\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"

# 跑单个测试
& $GD --headless --path "D:\Creation\WvsC" --quit-after 3000 "res://tests/test_battle_query.tscn"

# 跑全部测试（25 个）
$tests = Get-ChildItem "D:\Creation\WvsC\tests" -Filter "test_*.tscn" | % BaseName | Sort-Object
foreach ($t in $tests) {
  $out = & $GD --headless --path "D:\Creation\WvsC" --quit-after 3000 "res://tests/$t.tscn" 2>&1 | Out-String
  if ($out -match "ALL PASS") { "[PASS] $t" } else { "[FAIL] $t" }
}

# CSV → .tres（先预览）
& $GD --headless --path "D:\Creation\WvsC" --quit-after 3000 "res://tools/csv_cli.tscn" -- import all --dry
& $GD --headless --path "D:\Creation\WvsC" --quit-after 3000 "res://tools/csv_cli.tscn" -- import all

# .tres → CSV
& $GD --headless --path "D:\Creation\WvsC" --quit-after 3000 "res://tools/csv_cli.tscn" -- export all

# 只生成注册表
& $GD --headless --path "D:\Creation\WvsC" --quit-after 3000 "res://tools/csv_cli.tscn" -- registry

# 重出策划文档 PDF（需要 python + markdown + pypdf）
python "D:\Creation\WvsC\tools\md2pdf.py"
```

退出码：`0` = 成功，`1` = 校验失败 / 未知命令。

### 1.3 目录地图

| 目录 | 职责 |
|---|---|
| `Global/` | 全局单例：`events.gd`、`battle_api.gd`、`log_manager.gd`、`run_manager.gd`、`save_manager.gd`、`game_config.gd` |
| `Battle/` | 战斗场景与控制器：`battle_controller.gd`、`player_controller.gd`、`enemy_controller.gd`、`enemy_turn_planner` |
| `Core/Effects/` | 所有效果（31 个 `.gd`），含控制流与 `effect_base.gd` |
| `Core/Resolver/` | `effect_stack.gd`（LIFO 协程栈）、`skill_resolver.gd` |
| `Core/Query/` | **1.6 新增**：`battle_query.gd`、`battle_info_query.gd` |
| `Core/Log/` | **1.6 新增**：`battle_log.gd`（结构化战斗记录） |
| `Core/Character/` | `character_stats.gd`（运行时角色状态、存读档） |
| `Core/Status/` | `status.gd`、`status_component.gd` |
| `Core/Combat/` | `monster_deck.gd`（怪物共享牌堆）、`enemy_turn_planner.gd` |
| `Core/Tarot/` | `tarot_state.gd`、`tarot_effect_executor.gd` |
| `Core/Cards/` | `card_instance.gd`（继承 CardData） |
| `Deck/` | `deck_manager.gd`、`hand_manager.gd`、`deck_factory.gd` |
| `CustomResources/` | Resource 定义：`skill_data`、`character_data`、`status_data`、`card_data`、`tarot_*`、`run_config` |
| `Data/` | 生成的 `.tres`（**不要手改**） |
| `Design/Tables/` | 策划 CSV（唯一事实来源） |
| `Generated/` | 自动生成的注册表（7 个） |
| `tests/` | 25 个测试场景 |
| `addons/csv_tres/` | CSV ↔ TRES 工具（编辑器插件 + 核心） |
| `tools/` | `csv_cli.gd`（命令行）、`md2pdf.py`（文档转 PDF） |
| `开发文档/` | 设计/交接文档 |

---

## 2. 架构总览

### 2.1 全局单例（autoload，`project.godot`）

| 名称 | 文件 | 职责 |
|---|---|---|
| `Events` | `Global/events.gd` | 全局信号总线（战斗/卡牌/UI/存档） |
| `BattleAPI` | `Global/battle_api.gd` | **写侧门面**：伤害/治疗/护甲/即死等，统一走它 |
| `ChoiceService` | `Core/Choice/choice_service.gd` | 异步选择（塔罗三选一、检视等） |
| `RunManager` | `Global/run_manager.gd` | 周目/关卡/存档流程 |
| `SaveManager` | `Global/save_manager.gd` | 存读档 |
| `Log` | `Global/log_manager.gd` | 调试日志（F2 面板） |

> 1.6 **没有**新增 autoload。查询层是静态类（见 §3.5）。

### 2.2 战斗主链路

```
BattleController.start_battle()
  ├─ 创建 BattleLog（子节点，战斗作用域）
  ├─ 生成玩家/敌人（组件：Life/Block/Status/HandCard）
  ├─ MonsterDeck（52 张共享怪物牌堆）
  └─ TurnManager.start_player_turn()
        ├─ Events.turn_started（BattleLog 记录回合号）
        ├─ PlayerController: 抽牌 → 出牌 → 弃牌
        │     └─ SkillResolver.resolve_played_cards()
        │           ├─ Skill.create_effects()
        │           ├─ 逆序 push 到 EffectStack
        │           ├─ await resolve_all()   （LIFO 弹栈执行）
        │           └─ BattleLog.record_skill(skill, cards, targets)
        └─ EnemyController: plan_turn() → execute_action()
              └─ 敌方技能同样走 EffectStack
```

### 2.3 效果系统

- `Skill.effects: Array[ConfiguredEffect]`（`effect_script_path` + `params`）
- `Skill.create_effects()` → `BaseEffect` 实例 + `setup(params)`
- `BaseEffect.execute(context) -> void`：**命令式，无返回值**
- `EffectStack`：LIFO，`resolve_all()` 协程逐条 `await execute`
- **控制流效果只 push，不直接执行子效果**：
  - `ConditionalEffect`：算条件 → 压入选中分支
  - `SequenceEffect`：按顺序压入
  - `RepeatUntilEffect`：while 语义，把自己重新压栈实现 trampoline
- `_cf_depth` 嵌套上限 16
- `_resolving` 重入守卫：只有最外层驱动 pop

### 2.4 数据流

```
Design/Tables/*.csv  ──import──▶  Data/**.tres   ──▶  运行时
        ▲                              │
        └────────── export ────────────┘
                                       └──▶ Generated/*.gd（按目录扫描生成 {id: Resource}）
```

消费方：`preload("res://Generated/xxx.gd").get_entry(id)` / `.all_entries()` / `.all_values()`。

### 2.5 关键不变量（AI agent 必读）

1. **context 是浅拷贝**
   `EffectStack.push()` 和控制流都会 `context.duplicate()`。
   - 写**顶层 key**（`context["x"]=1`）：不会传给其他效果
   - 写**引用类型**（`Dictionary`/`Array`/`RefCounted`）：所有副本共享
   → 这就是 `vars` 共享袋能工作的原因。

2. **协程必须 `await`**
   调用含 `await` 的函数不写 `await` 是**编译期错误**（4.7 实测）；`await` 普通函数返回值正常。

3. **`targets` 是施法时选定的目标**，不是"每个效果的对象"。
   效果要自己指定对象，用 `params.target = "skill" | "self" | "all_enemies"`。

4. **一次技能链共用一个 `EffectStack`**（玩家/敌人/状态/塔罗全部一致），栈空才结束回合。

5. **全局类循环**：
   `BaseEffect → BattleQuery → StatusComponent → EffectStack → BaseEffect`。
   `BattleQuery._status_of()` **刻意不写 `StatusComponent` 类型注解**，加回去会编译失败。

6. **不要给 `BaseEffect.execute` 加返回值**：会让控制流必须 inline+await，改变反应链顺序（详 §3.5）。

---

## 3. 查询层（1.6 新增）

### 3.1 `BattleQuery`（`Core/Query/battle_query.gd`）

纯只读静态类，`snapshot(context) -> Dictionary` 生成条件表达式用的 `info`。

**29 个事实**见附录 A；另有 `target_<状态id>` / `caster_<状态id>`（11 个状态）。

约定：
- 缺失值一律 `0` / `false`，**绝不返回 null**（null 参与比较会让 Expression 执行失败，然后被当成 false 静默吞掉）
- 不缓存，每次求值现算
- 只读，不修改状态

### 3.2 `BattleInfoQuery`（`Core/Query/battle_info_query.gd`）

条件里的 `q` 查询对象（13 个方法，见附录 B）。只统计**当前回合**（`damage_taken_from_previous_turn` 除外）。

为什么用对象而不是 `info.xxx` 的多个 key：花色 4 × 点数 13 × 牌 id × 伤害类型 5 会 key 爆炸。

### 3.3 条件表达式作用域

`ConditionEvaluator.INPUT_NAMES`（12 个）：

```
caster / target / context / info / q / vars
target_hp / target_dead / target_block
caster_hp / caster_dead / repeat_count
```

- `info` 只在表达式文本含 `info` 时构建
- `q` 只在含 `q.` 时构建
- `vars` 是共享变量袋
- 旧的 `target_hp` 等仍可用

### 3.4 导入期条件校验

`CsvSchema.validate_param("condition" | "stop_condition", text)`，导入时执行四层检查：

1. `Expression.parse()` 语法
2. 裸标识符白名单（`Expression.parse` 不校验未知变量）
3. `info.<字段>` 白名单（`BattleQuery.is_valid_fact`）
4. `q.<方法>("字面量")` 方法名 + 花色/伤害类型字面量

写错会**导入失败并给出行号**，而不是运行时静默 false。

### 3.5 设计取舍（避免下一个 agent 走回头路）

| 决策 | 原因 |
|---|---|
| 查询用静态类，不做 autoload | 无生命周期/缓存失效问题；headless 测试零配置 |
| 不改 `execute -> Variant` | 控制流必须 inline + await，改变"反应型效果"的执行顺序；24 个效果全要动 |
| `info` 用 Dictionary，`q` 用对象 | `info` 便于标量点访问；`q` 解决维度爆炸与参数化查询 |
| `vars` 袋而不是散写 context | 顶层 key 不跨效果传播；`vars` 是引用类型，浅拷贝共享 |
| 动态选目标不做成独立效果 | `context` 每次 push 都复制，改 `targets` 传不出去；必须和消费效果在一起 |

---

## 4. 结构化战斗记录（1.6 新增）

`Core/Log/battle_log.gd`，由 `BattleController._ready()` 创建为子节点（**不是 autoload**，随战斗销毁）。

### 4.1 事件 id

| id | 来源 | params |
|---|---|---|
| `card_played` | `Events.card_played` | `card_id / suit / rank` |
| `card_discarded` | `Events.card_discarded` | `card_id / suit / rank / reason` |
| `skill_used` | `SkillResolver.record_skill()` | `skill / skill_name / pattern_type / total_damage / card_count / cards / targets` |
| `damage_dealt` | `Events.damage_dealt` | `source / target / amount / final_amount / damage_type` |
| `heal` | `Events.heal_applied` | `amount / actual` |
| `block_added` | `Events.block_added` | `target / amount` |
| `cards_drawn` | `Events.cards_drawn` | `count` |
| `turn_started` | `Events.turn_started` | `side / turn` |
| `turn_ended` | `Events.turn_ended` | `side / turn / draw_pile_size / discard_pile_size / hand_size` |

### 4.2 查询 API

```gdscript
entries_this_turn(id) / count_this_turn(id) / sum_this_turn(id, key)
count_this_turn_where(id, key, value) / sum_this_turn_where(id, key, value, sum_key)
last_this_turn(id)
entries_for_turn(turn, id) / count_turn_where(...) / sum_turn_where(...)
last_entry(id) / last_turn_end()
```

### 4.3 注意

- `BattleLog` **不再订阅** `Events.skill_resolved`；技能记录由 `SkillResolver` 调用 `record_skill()`（需要 skill 资源和原目标，信号里没有）。
- `record_skill` 把 `skill`（Resource）和 `targets`（Node 数组）存进 params（内存态，不序列化），供"回响"复现。
- 容量 `MAX_ENTRIES = 2000`，超出丢最老的。
- `recorded(entry)` 信号已就绪，**结构化日志 UI 还没做**（见 §9）。

---

## 5. 效果系统增强（1.6）

### 5.1 动态参数

`BaseEffect._param_int(context, key, default_value)`：

```json
{"amount": 5}                 // 静态
{"amount_expr": "info.hand_size"}   // 动态（可用 info / q / vars）
```

已接入：`damage`、`heal`、`block`、`draw`、`discard`、`apply_status`（`stacks_expr`）、`enemy_discard`、`enemy_draw`、`damage_lowest_enemy_chain`。

求值失败 → 记日志 + 用默认值（不中断技能）。

### 5.2 效果对象 `target`

```json
{"target": "skill"}        // 默认：context.targets（施法目标）
{"target": "self"}         // 施法者
{"target": "all_enemies"}  // 全部存活敌人
```

兼容旧参数 `self_target: true`（等价于 `target: self`）。

### 5.3 共享变量袋 `vars`

```json
{"name": "hand_before", "expr": "info.hand_size"}   // set_var
{"amount_expr": "vars.hand_before"}                  // 后续效果引用
{"condition": "vars.hand_before > vars.might_before"} // 条件引用
```

`EffectStack.push()` 保证 `context["vars"]` 存在；浅拷贝保留引用 → 同一技能链共享。

### 5.4 `apply_status` 强制叠加

| 参数 | 作用 |
|---|---|
| `force_stack: true` | 无视 `Refresh` 行为，强制叠加 |
| `ignore_max_stacks: true` | 无视 `max_stacks` 上限 |

### 5.5 新增效果别名

`enemy_discard`、`enemy_draw`、`set_var`、`replay_last_skill`、`damage_lowest_enemy_chain`（完整 27 个别名见附录 C）。

- `enemy_discard` / `enemy_draw`：操作敌方"威势"（`EnemyController._planned_hand`），会自动重算计划并刷新卡条
- `replay_last_skill`：读 `BattleLog` 最近一条 `skill_used`，用原目标复现；`_replay_depth` 上限 2 防递归
- `damage_lowest_enemy_chain`：动态选最低血目标 + 击杀连锁（伤害递增）
- `set_var`：写共享变量

### 5.6 控制流修复

| 修复 | 说明 |
|---|---|
| 循环条件求值失败 → 立即终止 | 不再"失败即继续"空跑 `max_repeats` |
| 循环计数按实例隔离 | `_loop_counts[instance_id]`，嵌套循环互不影响（内层从 0 开始） |
| `stop_condition` 导入期校验 | 之前只校验 `condition` |
| 分支多行 = 隐式顺序 | 同一 `parent`+`slot` 写多行按 `order` 执行，无需 `sequence` |

---

## 6. 数据与配置

### 6.1 CSV 主表（`Design/Tables/`，11 张）

| 表 | 文件 | 目标 | 说明 |
|---|---|---|---|
| 怪物 | `enemies/enemies.csv` | `Data/Enemies/` | 技能引用列表 |
| 怪物技能 | `enemy_skills/enemy_skills.csv` + `enemy_skill_effects.csv` | `Data/EnemySkills/` | 枚举 + 效果子表 |
| 玩家技能 | `skills/skills.csv` + `skill_effects.csv` | `Data/Skills/` | 25 行 / 47 条效果；支持 `parent`+`slot` 嵌套 |
| 状态 | `statuses/statuses.csv` + 4 个子表 | `Data/Statuses/` | 状态→触发器→效果 三层 |
| 战斗 | `battles/battles.csv` | `Data/Battles/` | 敌人/奖励/布局 |
| 卡牌 | `cards/cards.csv` + 2 个子表 | `Data/Cards/` | JQK 特殊行为 |
| 剧本 | `campaigns/campaigns.csv` + `campaign_stages.csv` | `Data/Campaigns/` | 关卡顺序 |
| 角色 | `characters/characters.csv` + `character_skills.csv` | `Data/` | 初始属性 + 技能槽位 |
| 塔罗关卡 | `tarot/<关卡>/cards.csv` + `card_effect.csv` + `deck.csv` + `deck_constraints.csv` + `deck_effect.csv` | `Data/Tarot/<关卡>/` | 一幕一套 |
| 共享隐藏塔罗 | `tarot/hidden/cards.csv` + `card_effect.csv` | `Data/Tarot/hidden/cards/` | 各关之外，可重复插入 |

> `Design/` 下的 `.gdignore` **必须保留**。

### 6.2 角色与技能槽位（1.6 重构）

- `SkillData` **不再有** `player_default_slot`
- `CharacterData.skill_slots: Array[CharacterSkillSlot]`（`slot` + `skill`）
- CSV：`characters/character_skills.csv`：`character_id, order, slot, skill`
- slot = 牌型枚举名（`PAIR`/`STRAIGHT`/…）或花色枚举名（`SPADE`/`HEART`/…），**互斥**
- `characters.csv` 新增 `discard_retain`：弃牌阶段有效上限 = `base_max_hand_size + discard_retain`

### 6.3 塔罗

- 每关一套表；`deck.tres` 的 `hidden_cards` 一般为空
- 共享隐藏牌在 `Data/Tarot/hidden/`，通过 `RunConfig.special_tarot_pool` 加载（`Generated/tarot_hidden_registry.gd`）
- 插入语义是"查用"不是"取走"（`TarotState.find_special_card`），可重复使用
- `TarotState` 用唯一句柄 `"<card_id>#<seq>"`；塔罗文件名 ≠ card_id

### 6.4 状态变更（破坏性）

**毒（poison）**：`Refresh / max_stacks=10` → **`Stack / max_stacks=999`**。
现在重复施加会叠层，且没有实际上限。

### 6.5 生成注册表（`Generated/`，7 个）

`enemy_registry`、`enemy_skill_registry`、`skill_registry`、`status_registry`、`card_registry`、`campaign_registry`、`tarot_hidden_registry`。

---

## 7. 10 个新技能（未绑定槽位）

| # | id | 名称 | 牌型 | 目标 | 结构 | 控制台 |
|---|---|---|---|---|---|---|
| 1 | `poison_burst` | 毒素激发 | Pair | 单体敌人 | `conditional(info.target_poison>0)` → 翻倍 / +5 层 | `Skill poison_burst Enemy_0` |
| 2 | `kings_flame` | 君之焰 | Flush | 全体 | `damage 6` + `repeat_until(hand_size<=0)` → `discard random 1` | `Skill kings_flame` |
| 3 | `mana_cycle` | 法力循环 | Straight | 自身 | `conditional(draw_pile<10)` → `heal 5` / `draw 5` | `Skill mana_cycle` |
| 4 | `grand_finale` | 魔力迸发 | Full House | 全体 | 四花色 → `heal 4` + `block 4(self)` + `易伤4(all)` + `damage 4(all)` | `Skill grand_finale` |
| 5 | `silver_flash` | 银光闪耀 | Three Of A Kind | 全体 | `enemy_discard 1`（每个敌人威势首张 + 重算） | `Skill silver_flash` |
| 6 | `winner_takes_all` | 胜者通吃 | Four Of A Kind | 单体敌人 | `set_var`×2 → 弃双方 → `conditional` → `draw`/`enemy_draw` | `Skill winner_takes_all Enemy_0` |
| 7 | `echo` | 回响 | Pair | 自身 | `replay_last_skill`（原目标） | `Skill echo` |
| 8 | `back_in_time` | 回到过去 | Straight | 自身 | `heal` + `amount_expr: info.draw_pile_gap_last_turn` | `Skill back_in_time` |
| 9 | `vengeance` | 复仇一击 | Pair | 单体敌人 | `conditional(q.damage_taken_from_previous_turn()>0)` → 12 / 6 | `Skill vengeance Enemy_0` |
| 10 | `wither` | 凋零 | Flush | 全体 | `damage_lowest_enemy_chain`（4 起，每杀 +1） | `Skill wither` |

**均未写入 `character_skills.csv`**，所以不会在日常出牌中触发；用控制台或之后绑定槽位。

复杂示例（胜者通吃，纯组合，无专用效果）：

```csv
winner_takes_all,1,,,set_var,,,,,"{""name"":""hand_before"",""expr"":""info.hand_size""}"
winner_takes_all,2,,,set_var,,,,,"{""name"":""might_before"",""expr"":""info.target_might_count""}"
winner_takes_all,3,,,discard,,,,,"{""amount_expr"":""vars.hand_before"",""source"":""winner_takes_all""}"
winner_takes_all,4,,,enemy_discard,,,,,"{""amount_expr"":""vars.might_before""}"
winner_takes_all,5,,,conditional,,,,,"{""condition"":""vars.hand_before > vars.might_before""}"
winner_takes_all,6,5,if_true,draw,,,,,"{""amount_expr"":""vars.hand_before""}"
winner_takes_all,7,5,if_false,enemy_draw,,,,,"{""amount_expr"":""vars.might_before""}"
```

---

## 8. 测试

### 8.1 状态

**25/25 全部通过**（2026-10 验证）。

核心 12 个：

`test_control_flow`、`test_csv_roundtrip`、`test_console_skill`、`test_tarot_state`、`test_tarot_primitive`、`test_tarot_draw_flow`、`test_save_load_tarot`、`test_e2e_tarot_flow`、`test_skill_resolver_chain`、`test_battle_query`、`test_battle_log`、`test_skill_params`

其余：`test_e2e_multi_stage`、`test_enemy_battle_smoke`、`test_enemy_plan_timing`、`test_enemy_turn_planner`、`test_hold_destroy`、`test_monster_deck`、`test_pattern_candidates`、`test_run_seed`、`test_save_load_recovery`、`test_seed_ui_smoke`、`test_status_source`、`test_tarot_draw_integration`、`test_tarot_draw_view`

### 8.2 覆盖点（1.6 新增）

| 测试 | 覆盖 |
|---|---|
| `test_battle_query` | `info` 全字段、`q` 求值、导入校验、上回合查询、抽牌堆差额 |
| `test_battle_log` | 9 类事件、回合隔离、维度查询、`end_battle` |
| `test_skill_params` | 动态参数、`target`、毒翻倍、随机弃牌、`vars`、胜者通吃组合（A/B 分支） |
| `test_console_skill` | 控制台释放 + 毒素激发端到端（+5 → 10） |

### 8.3 测试写法约定

- 测试脚本 `extends Node`，配套 `.tscn`，`_ready()` 里 `await`，结束 `get_tree().quit(0/1)`
- 失败打印 `FAIL`，成功打印 `ALL PASS`
- `test_control_flow` 成功后用 `OS.kill(OS.get_process_id())` 规避 4.7 引擎退出崩溃（上游 #117975，4.8 修复）

---

## 9. 已知限制与坑

### 9.1 未完成

| 项 | 状态 |
|---|---|
| 结构化战斗日志 UI | `BattleLog.recorded` 已就绪，`BattleLogUI` 仍只显示文本 |
| 10 个技能绑定槽位 | 未绑定，只能用控制台 |
| `silver_flash` / `winner_takes_all` / `echo` / `wither` 实战验证 | 只做了单元/组合测试，敌方计划链路未在真机跑 |
| 策划文档 PDF | 指南/速查卡最后更新于 1.6 前，需重出（`python tools/md2pdf.py`） |
| `Demo1.5.md` | 内容已过时，本文取代；可考虑删除或加跳转横幅 |

### 9.2 技术坑

| 坑 | 说明 |
|---|---|
| 全局类循环 | `BaseEffect → BattleQuery → StatusComponent → EffectStack → BaseEffect`；`_status_of` 不能加类型注解 |
| context 浅拷贝 | 顶层 key 不传播，引用类型共享；跨效果传值用 `vars` |
| 协程 | 调协程不 `await` 是编译错误；`await` 普通函数返回值正常 |
| `EffectStack` 重入 | `_resolving` 守卫；内层只 push，最外层驱动 pop |
| `MAX_RESOLVE_DEPTH=1000` | 数的是弹栈次数；50 轮 × 30 效果会中途清栈 |
| 循环计数 | 按实例 id 存 `_loop_counts`；嵌套循环独立 |
| CSV 脏数据 | 改表前先 `export all` 建基线，否则会提示别的表全变 |
| 塔罗句柄 | `card_id#seq`；文件名 ≠ card_id |
| `hand_manager` | 玩家技能 context 里不一定有；效果用 `_get_hand_manager` 兜底 |
| 敌方威势 | `_planned_hand` 私有；只能通过 `discard_planned/refill_planned/replan` 操作 |
| 文档一致性 | `info` 事实/`q` 方法/效果别名都是手写进指南的，改代码后要同步 |

---

## 10. 下一步建议（按优先级）

1. **把 10 个技能绑定到梅林槽位**（或新建测试角色），做一轮实战验证
2. **结构化日志 UI**：`BattleLogUI` 接 `BattleLog.recorded`，做过滤/分回合/详情
3. **补 enemy 侧效果的回归测试**（`silver_flash` / `winner_takes_all` 需要真实敌人计划）
4. **更新策划指南 + PDF**（新增 5 个别名、动态参数、`target`、`vars`、新 info 事实）
5. 清理 `Demo1.5.md`（删除或加"已被 1.6 取代"横幅）
6. 可选：`repeat_until` 的弹栈预算与 `max_repeats` 对齐（避免长循环撞 1000 上限）

---

## 附录 A：`info` 事实（29）

| 分组 | 字段 |
|---|---|
| 目标 | `target_hp` `target_max_hp` `target_block` `target_dead` |
| 施法者 | `caster_hp` `caster_max_hp` `caster_block` `caster_dead` |
| 敌人 | `enemy_count` `lowest_enemy_hp` `highest_enemy_hp` `target_might_count` |
| 资源 | `hand_size` `draw_pile_size` `discard_pile_size` `deck_total` `gold` |
| 回合 | `turn_number` `repeat_count` |
| 本回合 | `cards_played_this_turn` `skills_used_this_turn` `cards_drawn_this_turn` `cards_discarded_this_turn` `damage_dealt_this_turn` `damage_taken_this_turn` `heal_this_turn` `block_gained_this_turn` |
| 上回合 | `draw_pile_size_last_turn_end` `draw_pile_gap_last_turn` |
| 状态 | `target_<状态id>` / `caster_<状态id>`（11 个状态，缺失=0） |

## 附录 B：`q` 方法（13）

`played_suit` / `played_rank` / `played_card` / `discarded_suit` / `discarded_card` / `discarded_reason` / `damage_dealt_of_type` / `damage_taken_of_type` / `damage_dealt_by` / `damage_taken_from` / `skill_used` / `skill_named` / `damage_taken_from_previous_turn`

## 附录 C：效果别名（27）

`damage` `dot` `player_damage` `heal` `block` `strip_block` `draw` `buff_draw` `apply_status` `cleanse` `corruption` `cycle` `scry` `discard` `discard_cards` `discard_from_draw` `destroy_from_discard` `destroy_selected` `execute` `sequence` `conditional` `repeat_until` `enemy_discard` `enemy_draw` `replay_last_skill` `damage_lowest_enemy_chain` `set_var`

## 附录 D：状态 id（11）

`avalon_protection` `berserk` `divine_shield` `fraying` `poison` `pressure` `strength` `suppress` `thorns` `vigor` `vulnerable`

## 附录 E：枚举速查

| 列 | 可填 |
|---|---|
| `pattern_type` | `Invalid` `Single` `Pair` `Three Of A Kind` `Straight` `Flush` `Full House` `Four Of A Kind` |
| `target_type` | `None` `Self` `Player` `Single Enemy` `All Enemies` |
| `rarity` | `Common` `Uncommon` `Rare` `Legendary` |
| `suit` | `Spade` `Heart` `Club` `Diamond` |
| `card_type` | `Normal` `Passive Hold` `Passive Trigger` `Active` `Big Joker` `Small Joker` |
| `stack_behavior` | `Refresh` `Stack` |
| `disposition` | `Positive` `Negative` `Neutral` |
| `trigger_type` | `Periodic` `Reactive` `Manual` |
| `battle_type` | `Normal` `Elite` `Boss` `Event` |
| `damage_type` | 空=`physical`；`poison` `burn` `bleed` `force` |

## 附录 F：关键文件索引

| 主题 | 文件 |
|---|---|
| 查询 | `Core/Query/battle_query.gd`、`Core/Query/battle_info_query.gd` |
| 条件 | `Core/Effects/condition_evaluator.gd` |
| 记录 | `Core/Log/battle_log.gd` |
| 效果基类 | `Core/Effects/effect_base.gd` |
| 控制流 | `Core/Effects/conditional_effect.gd`、`sequence_effect.gd`、`repeat_until_effect.gd`、`control_flow_util.gd` |
| 栈 | `Core/Resolver/effect_stack.gd` |
| 技能结算 | `Core/Resolver/skill_resolver.gd` |
| 战斗 | `Battle/battle_controller.gd`、`player_controller.gd`、`enemy_controller.gd` |
| 敌方威势 | `Battle/enemy_controller.gd`（`discard_planned` / `refill_planned` / `replan`） |
| CSV schema | `addons/csv_tres/core/csv_schema.gd` |
| 导入/导出 | `addons/csv_tres/core/csv_importer.gd`、`csv_exporter.gd` |
| 命令行 | `tools/csv_cli.gd` |
| 文档 PDF | `tools/md2pdf.py` |

## 附录 G：控制台命令

| 命令 | 说明 |
|---|---|
| `Skill <技能id> [目标id]` | 释放技能（单体对敌需目标，如 `Enemy_0`） |
| `Effect <效果名> <参数...> [目标id]` | 直接执行效果 |
| `Kill <目标id>` | 杀死目标 |
| `Status_on / Status_off / Status_trigger` | 状态调试 |
| `Victory` | 直接胜利 |

开关：F2 日志面板，Tab 简/详，F3 帮助，F5 重开。
