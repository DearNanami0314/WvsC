# WvsC — 法师大战克苏鲁 项目状态文档

> **文档用途**：为新会话大模型快速建立项目心智模型。读完本文件即可上手任何模块。
> **最后更新**：2026-07-22

---

## 0. 项目概览

**项目名**：WvsC（法师大战克苏鲁）
**类型**：扑克牌型机制 + Roguelike 构筑卡牌游戏（类《杀戮尖塔》但有核心差异）
**引擎**：Godot 4.7.1 stable（GL Compatibility 渲染）
**主语言**：GDScript（snake_case 文件名 / PascalCase class_name / 过去式信号）
**项目路径**：`D:\Creation\WvsC`
**Godot 可执行**：`D:\En\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe`
**主场景**：`res://Scenes/UI/main_menu.tscn`（主菜单驱动的流程，autoload 阶段不自动启动周目）
**运行时存档位置**：`%APPDATA%\Godot\app_userdata\WvsC\save.json`（单槽位，JSON）

### 核心差异（vs STS）
- **扑克牌型触发技能**：单张/对子/三条/顺子/同花/葫芦/四条 → 触发对应技能
- **牌堆即生命**：就绪/弃牌/销毁三堆，抽牌堆空 = 战斗失败
- **JQK 大小王**：持有型 / 被动型 / 主动型 / 奥义 — `CardSpecialData` 配置
- **剧中腐化机制**：被腐蚀的牌不可用于组建牌型
- **跨战斗持久 HP + 牌堆**：HP 不在战斗间回满，牌堆也不洗回（如 STS）

---

## 1. 顶层目录结构

```
D:\Creation\WvsC\
├── Art\               # 美术资源（simhei.ttf 为默认字体、Status 图标、Scene 背景、UI 图标）
├── Battle\            # 战斗场景脚本（BattleController + PlayerController + EnemyController + AI）
├── Core\              # 纯逻辑核心（场景无关）
│   ├── Cards\         # CardInstance / CardSpecialData / EffectSequence
│   ├── Character\     # CharacterStats（角色运行时状态）
│   ├── Choice\        # 通用选择服务（ChoiceService autoload + Provider 模式）
│   ├── Components\    # 组件（LifeComponent / BlockComponent / HandCardComponent）
│   ├── Debug\         # CommandProcessor（控制台指令）
│   ├── Effects\       # BaseEffect + 子类(Damage/Dot/Heal/Block/Draw/Discard/Scry/Cycle/Cleanse/Corruption/...)
│   ├── Pattern\       # PatternEngine + PatternTypes（牌型识别）
│   ├── Resolver\      # SkillResolver + EffectStack（LIFO 结算）
│   ├── Rules\         # DefeatRule（失败判定）
│   ├── Run\           # RunState（周目进度）
│   ├── Skills\        # SkillLibrary（通过 id 查 Skill，存档反序列化用）
│   ├── Status\        # StatusComponent + Status（状态系统）
│   └── Turn\          # TurnManager + Phase（回合/阶段）
├── CustomResources\   # 资源脚本类（CardData / Skill / StatusData / RunConfig / ExploreNode* / BattleConfig / EnemyData 等）
├── Data\              # .tres 配置数据（数据驱动）
│   ├── Battles\       # 4 场战斗配置
│   ├── Cards\         # 12 张 JQK 特殊牌 + 2 张大小王
│   ├── Enemies\       # 4 个敌人数据
│   ├── Skills\        # 14 个技能模板
│   ├── Statuses\      # 11 个状态模板
│   └── merlin.tres    # 主角梅林 CharacterData
├── Deck\              # DeckFactory + DeckManager + HandManager
├── Docs\              # 中文设计文档（状态效果参数总表）
├── Global\            # Autoload 单例（Events / BattleAPI / ChoiceService / RunManager / SaveManager / Log / GameConfig）
├── Scenes\            # UI / 探索场景脚本与 .tscn
│   ├── Battle\        # 战斗 UI
│   ├── CardUI\        # CardUI（拖拽/选中状态机）
│   ├── Exploration\   # Exploration Manager + 各 Panel
│   └── UI\            # 主菜单 + HUD + LogPanel + HelpPanel + SituationPanel + SystemHUD
├── tests\             # headless 集成测试（可 godot --headless 跑）
├── 版本\              # 已导出的 .exe / .pck 版本
├── project.godot      # 项目配置（autoload 列表在此）
└── slay-the-spire-godot-framework.md  # 项目起源设计草稿
```

### 1.1 Autoload 单例（`project.godot` 注册）

| 单例名 | 脚本路径 | 职责 |
|---|---|---|
| `Events` | `res://Global/events.gd` | 全局事件总线（约 40 个信号） |
| `BattleAPI` | `res://Global/battle_api.gd` | 战斗委托层（伤害/治疗/护甲 API） |
| `ChoiceService` | `res://Core/Choice/choice_service.gd` | 通用异步选择服务 |
| `RunManager` | `res://Global/run_manager.gd` | 周目生命周期 + 场景切换调度 |
| `SaveManager` | `res://Global/save_manager.gd` | 单槽位自动存档读写 |
| `Log` | `res://Global/log_manager.gd` | 简略/详细日志 + 控制台 + 跨场景 UI 面板持有 |

启动顺序：autoload 按 project.godot 列表顺序加载。`Log._ready()` 实例化 LogPanel / HelpPanel / SituationPanel 并 `call_deferred("add_child", ...)` 挂到 root，实现跨场景持久 UI。

---

## 2. 核心架构与游戏循环

### 2.1 主菜单驱动流程

```
启动 -> main_menu.tscn
  ├─ 新游戏 -> RunManager.start_new_demo_run()
  │   ├─ 创建 CharacterStats.init_from_data(merlin.tres)
  │   ├─ 创建 RunState.init(_build_test_run_config())
  │   └─ _transition_to_exploration() [change_scene_to_file]
  └─ 加载游戏 -> RunManager.load_saved_run()
      ├─ init_from_data(merlin.tres) 重建基础引用（大小王等）
      ├─ load_from_save(save) 覆盖 HP/牌堆三件套/技能/modifiers/flags/stage_index
      └─ _transition_to_exploration()
```

### 2.2 周目循环（ExplorationManager + RunState）

`RunState` 持有 `current_node_id` 与 `visited_node_ids`。`ExplorationManager` 在 `_ready` 检查 `RunManager.run_state` 是否存在，决定是进入起始节点还是从战斗返回处理。

节点类型（`CustomResources/*_node.gd`）：
- `NarrativeNode` — 叙事面板（说话人 + 文本）→ 点继续 → advance_to next_node_id
- `ChoiceNode` — 选项面板（ExploreOption 列表，每个含条件 + StatEffect + next_node_id）
- `BattleNode` — 触发战斗（持有 BattleConfig + victory/defeat_next_node + 奖励）
- `ShopNode` — 商店（卡牌购买 + 删卡服务 + 离开）
- `SettlementNode` — 周目结算

`ExplorationManager._enter_current_node` 自动调用 `SaveManager.save_game()`（每节点自动存档）。`RunManager.start_battle` 同样存档（保存的是战斗**开始**时的状态）。

### 2.3 战斗循环（BattleController + TurnManager）

```
BattleController._ready -> start_battle() -> start_player_turn()
  └-> TurnManager.start_player_turn() -> emit Events.turn_started(PLAYER)
      └-> StatusComponent._on_turn_started(PLAYER):
          ├─ _decay_caster_statuses(PLAYER)   # 按 caster_side 匹配衰减
          └─ if owner_side==PLAYER: _on_periodic_event("turn_start")  # PERIODIC 触发
      └-> advance_phase() -> emit Events.phase_changed(TURN_START)
          └-> StatusComponent._on_phase_changed: 跳过 TURN_START（避免与 turn_started 重复）
      └-> complete_current_phase() -> _perform_phase_advance() -> DRAW
          └-> PlayerController 进入抽牌阶段（固定抽 N 张）
          └-> PLAY -> 玩家自由出牌（SkillResolver 结算）
          └-> DISCARD -> 弃牌阶段
          └-> TURN_END -> emit Events.turn_ended(PLAYER)
              └-> start_enemy_turn() -> 各 EnemyController 串行执行动作
              └-> start_player_turn() (下一回合)
```

### 2.4 牌型与技能结算

```
玩家选中卡牌 -> SkillResolver.resolve_played_cards(cards, pattern_type, context)
  ├─ PatternEngine.detect(cards) 识别牌型
  ├─ get_skill_for_pattern(pattern_type, cards) 查 Skill.tres
  │   - 单张按花色 (♠♥♣♦ 四种 single_* 技能)
  │   - 其他牌型按 _skill_database 字典映射
  ├─ Skill.create_effects()  # 把 ConfiguredEffect 数组转 BaseEffect 实例
  ├─ _collect_passive_trigger_effects(cards, before, after)  # 被动 JQK 加额外效果
  └─ LIFO 压栈到 EffectStack: after -> 主技能 -> before
      └-> effect_stack.resolve_all() 循环 pop + execute()
```

### 2.5 状态系统（StatusComponent）

挂在玩家/敌人节点下，持有 `_statuses: Array[Status]`。每个状态有：
- **`StatusData`** (.tres)：模板（id、max_stacks、stack_behavior、triggers、tick_decay、decays_caster_turn、flat_damage_reduction 等）
- **`StatusTrigger`** (.tres 内嵌)：`trigger_type` ∈ {PERIODIC, REACTIVE, MANUAL}，含 event_name/signal_name/trigger_id + min_stacks + effects
- **`Status`** (运行时 RefCounted)：`current_stacks` + `caster_side` + `decay_delay`

**衰减机制（关键）**：
- **`decays_caster_turn=true`**：在**释放者**回合开始时 -1 层（`_decay_caster_statuses(side)`）。`caster_side=-1` 默认走携带者自己回合。`decay_delay>0` 时跳过本次衰减只减 delay（用于"战斗开始时施加的 buff"等保护）
- **`tick_decay>0`**：在 PERIODIC 触发后**额外**减层数（中毒机制），归零则移除
- **永久状态**：`decays_caster_turn=false` 且无 PERIODIC trigger（狂暴、阿瓦隆庇护）

**Poison/DoT 合并路径**（本会话新增）：
- `poison.tres` 用 `DotDamageEffect`（非 DamageEffect）
- `StatusComponent._on_periodic_event` 检测 `_all_effects_are_dot(trigger.effects)`，是则压 1 个 effect（context.status_stacks 决定 amount 倍率），而非按 stacks 重复
- DotDamageEffect 走 `BattleAPI.deal_damage_ignore_block`，跳过 Strength/Vulnerable/护甲，但应用弱点/抗力/免疫，一次发 stacks 点伤害 + emit `damage_dealt(... damage_type="poison")`

---

## 3. 状态触发器 + 伤害链路（关键，本次会话大量改动在此）

### 3.1 damage_dealt 信号签名

`Events.damage_dealt(source: String, target: String, amount: int, final_amount: int, damage_type: String)`

`damage_type` 取值：
- `"slash"` / `"pierce"` / `"blunt"` — 物理攻击，走护甲/力量/易伤/固定减伤
- `"poison"` / `"burn"` / `"freeze"` — DoT（无视护甲、不吃力量/易伤/固定减伤，但仍吃弱点/抗力/免疫）
- `"force"` / `"psychic"` / `"radiant"` / `"necrotic"` — 其他伤害类型
- 空值或旧版 `"physical"` 统一归一化为 `"slash"`

### 3.2 damage_dealt 监听者

| 监听者 | 路径 | 过滤逻辑 |
|---|---|---|
| `BattleController._on_damage_dealt` | `Battle/battle_controller.gd:409` | 不过滤（时间条推进仍对 DoT 响应） |
| `StatusComponent._on_damage_dealt` | `Core/Status/status_component.gd` | 当前通用伤害触发；仅 `final_amount <= 0` 时跳过（避免空反弹） |
| `BloodlustCharm._on_damage_dealt` | `Battle/relics/bloodlust_charm.gd` | 当前通用伤害触发；仍要求 `final_amount >= 3` |

### 3.3 三种 DamageEffect

| 效果 | 路径 | 用途 |
|---|---|---|
| `DamageEffect` | `Core/Effects/damage_effect.gd` | 普通攻击伤害（走护甲、吃 Strength/Vulnerable） |
| `DotDamageEffect` | `Core/Effects/dot_damage_effect.gd` | DoT 伤害（无视护甲、不修正、target=poison） |
| `deal_damage_ignore_block` API | `Global/battle_api.gd` | 力场/DoT 走此路径 |

---

## 4. 数据驱动资源清单

### 4.1 Skills (14 个) `Data/Skills/*.tres`

| 类别 | ID | 说明 |
|---|---|---|
| 单张 | `single_spade/heart/club/diamond` | 按花色区分（伤害/治疗/护甲/抽牌） |
| 单张 | `single_slash` | 通用单张 |
| 牌型 | `pair_double_strike` / `merlin_pair_heal` | 对子 |
| 牌型 | `three_great_bash` | 三条 |
| 牌型 | `merlin_straight_dmg` / `straight_storm_blade` | 顺子 |
| 牌型 | `flush_element_burst` / `merlin_flush_shield` | 同花 |
| 牌型 | `full_house_iron_assault` | 葫芦 |
| 牌型 | `four_kind_ruin_fist` | 四条 |

### 4.2 Statuses (11 个) `Data/Statuses/*.tres`

| ID | 机制 | 关键字段 |
|---|---|---|
| `poison` | PERIODIC turn_start DotDamageEffect amount=1, damage_type=poison | tick_decay=1, max_stacks=10 |
| `thorns` | REACTIVE signal=damage_dealt 反弹 | decays_caster_turn=true |
| `vulnerable` | 被动吃 1.5× 伤害（DamageEffect 内 hook） | decays_caster_turn=true, max_stacks=99, STACK |
| `strength` | 被动 +1 伤害（DamageEffect 内 hook） | 永久 |
| `vigor` | 被动加成 | decays_caster_turn=true |
| `fraying` | 衰败 | decays_caster_turn=true |
| `suppress` | 抑制 | decays_caster_turn=true |
| `pressure` | 压力 | decays_caster_turn=true |
| `divine_shield` | 闪避（BattleAPI 消耗一层免疫） | decays_caster_turn=true |
| `berserk` | PERIODIC turn_start，不衰减 | 永久 |
| `avalon_protection` | flat_damage_reduction=1 | 永久 |

### 4.3 Cards (14 个) `Data/Cards/*.tres`

12 张 JQK（4 花色 × J/Q/K）+ `joker_big` + `joker_small`。基础牌（A~10 × 4 花色）由 `DeckFactory._make_base_card` 在运行时生成，id 格式 `"{suit_int}_{rank}"`（如 `"3_10"` 即 ♦ 10）。

### 4.4 Enemies (4 个) `Data/Enemies/*.tres`

| ID | 用途 |
|---|---|
| `villager` | 教学 1 战 2 村民 |
| `deep_one` | 深潜者 |
| `fanatic_priest` | 精英战狂信者祭司 |
| `boss_tentacle` | BOSS 千面之魔触须 |

### 4.5 Battles (4 场) `Data/Battles/*.tres`

`villager_battle` / `villager_deepone_battle` / `elite_priest_battle` / `boss_tentacle`，结构见 `BattleConfig`（enemies + action_order + 布局 + 奖励 + 前置/后置 flags）。

### 4.6 角色 `Data/merlin.tres`

`CharacterData`：id="merlin" / base_hp=60 / base_cards_per_turn=5 / base_max_hand_size=8 / exclusive_skills=[pair_heal, straight_dmg, flush_shield] / big_joker + little_joker

### 4.7 尚未独立 .tres 的周目配置

`RunManager._build_test_run_config()` 在代码里硬编码 Demo 周目的 10 个节点（NarrativeNode / ChoiceNode / BattleNode / ShopNode / SettlementNode），未来应改为 `Data/Runs/demo_run.tres`。

---

## 5. UI / 场景结构

### 5.1 全局 UI 层（跨场景持久）

节点挂载方式：`LogManager._ready()` 用 `call_deferred("add_child", panel)` 挂到 root。

| 节点 | 路径 | 快捷键 | 触发方式 |
|---|---|---|---|
| `LogPanel` | `Scenes/UI/log_panel.tscn` | F2 | `Log._panel.toggle_from_shortcut()` |
| `HelpPanel` | `Scenes/UI/help_panel.tscn` | F3 | `Log._help_panel.toggle()` |
| `SituationPanel` | `Scenes/UI/situation_panel.tscn` | F5 | `Log._situation_panel.toggle()` |

`LogPanel.LogText` 配置：`selection_enabled=true` + `selection_focus_mode=2` + `context_menu_enabled=true`（本次会话修复，让 log 文字可光标选中复制）。

### 5.2 场景内 UI（SystemHUD）

`Scenes/UI/system_hud.tscn` 在 `battle.tscn` 和 `exploration.tscn` 都有实例。右上角按钮：菜单 / 日志 / 帮助 / 情况 / 设置。

F1 菜单面板（本次会话大改）：
- "重新载入" → `RunManager.load_saved_run()` 直接恢复存档（无需经主菜单）
- "回到主菜单" → change_scene main_menu
- "退出游戏" → `get_tree().quit()`
- InfoLabel 显示自动存档信息（时间/节点/关卡），用 `%InfoLabel` unique_name_in_owner 直引用（之前用 `get_node_or_null("VBox/InfoLabel")` 路径错导致面板永远显示"自动存档：无"）

### 5.3 战斗场景

```
Battle (battle.tscn, root=BattleController Node2D)
├── TurnManager (Node)
├── PlayerController (Node) -> DeckManager + HandManager + PatternEngine + SkillResolver
├── BattlefieldLayer (Node2D)
│   └── EnemyContainer (Node2D) -> Enemy_0, Enemy_1, ... (实例化 enemy.tscn)
├── PlayerHUD (含 HandUI + PlayerHud + JokerPanel + StatusBarUI + SituationalUI 等)
├── GlobalTimeBarUI (CanvasLayer)
└── SystemHUD (CanvasLayer)
```

### 5.4 探索场景

```
Exploration (exploration.tscn, root=ExplorationManager Node2D)
├── BackgroundLayer/Background (TextureRect)
├── NarrativePanel (CanvasLayer)
├── ChoicePanel (CanvasLayer)
├── ShopPanel (CanvasLayer)
├── SettlementPanel (CanvasLayer)
└── SystemHUD (CanvasLayer)
```

---

## 6. 存档系统（本次会话深度修复）

### 6.1 触发点（纯自动，玩家不可手动存档）

| 时机 | 调用点 | 保存的状态 |
|---|---|---|
| 进入探索节点 | `ExplorationManager._enter_current_node` | 节点入口 HP + 完整牌堆 |
| 进入战斗节点 | `RunManager.start_battle` | 战斗**开始**前状态（战斗中途读档会丢弃当前战斗回到节点入口） |

### 6.2 序列化方案（重点）

`CharacterStats` 含 `CardInstance`（RefCounted）与 `Skill`（Resource），JSON 无法直接序列化。已实施方案：

- **牌堆三件套** → `[{id, corrupted, instance_id}, ...]`，读档时 `DeckFactory.get_card_by_id(id)` 查回 CardData + `CardInstance.from_template` 重建（保留 corrupted 和 instance_id）
- **技能列表** → `[{id}, ...]`，读档时 `SkillLibrary.get_skill_by_id(id)` 查回 Skill .tres
- **大小王 `big_joker` / `little_joker`** — 不入存档，由 `init_from_data(merlin.tres)` 重建（角色不会运行时换王）

### 6.3 反序列化流程

```
RunManager.load_saved_run:
  1. _build_test_run_config()  # 当前硬编码周目配置
  2. RunState.new() + load_from_save(...)  # 恢复 current_node_id 等
  3. CharacterStats.new()
  4. character_stats.init_from_data(merlin.tres)  # 重建大小王 + 初始牌堆 + 初始技能
  5. character_stats.load_from_save(save_data["character_stats"])  # 覆盖：HP/牌堆/技能/modifiers/flags/stage_index
  6. _transition_to_exploration()  # change_scene_to_file(exploration.tscn)
```

**潜在坑**（本次会话已修）：旧版本 `load_from_save` 注释写 "跳过 JSON 数据"，导致 `init_from_data` 重建的初始满牌堆 + 初始技能被保留 → 测试者反馈"载入存档变成初始满状态角色挑战当前关卡"。已用 `DeckFactory` + `SkillLibrary` 反序列化覆盖。

### 6.4 类型签名修复

`CharacterStats.skills: Array[Skill]` 是强类型数组，`_deserialize_skills` 必须返回 `Array[Skill]` 而非 `Array`，否则 Godot 报 "Trying to assign an array of type 'Array' to a variable of type 'Array[Skill]'"。

---

## 7. 命名与风格约定

| 类别 | 约定 | 示例 |
|---|---|---|
| 文件名 | snake_case | `damage_effect.gd` / `battle_controller.gd` |
| 类名 | PascalCase + `class_name` | `class_name DamageEffect extends BaseEffect` |
| 信号名 | snake_case 过去式 | `card_played`, `enemy_turn_ended`, `damage_dealt` |
| Autoload 单例 | PascalCase（无 class_name，避免冲突） | `Events` / `BattleAPI` / `RunManager` |
| 常量 | SCREAMING_SNAKE_CASE | `MAX_RESOLVE_DEPTH`, `VULNERABLE_MULTIPLIER` |
| @export | `@export var name: Type` 强类型优先 | `@export var max_hp: int = 10` |
| 信号回调 | `_on_xxx` | `_on_damage_dealt()`, `_on_turn_started()` |
| 私有 | 下划线前缀 | `_statuses`, `_emit_damage_signal()` |

**Autoload 跨脚本引用**：因 Godot 全局 class_name 注册顺序不稳定（特别是 status_component.gd 等编译期引用 SkillLibrary / DeckFactory 时可能找不到），用 `const _SkillLibrary := preload("res://...")` 显式 preload 引用更稳。

---

## 8. 信息传递与扩展模式

### 8.1 全局信号（Events）

`Events` 持有约 40 个信号，分四类：
- 卡牌交互（`card_drag_started/ended`, `card_played`, `skill_resolve_started/resolved/finished` 等）
- 回合/阶段（`turn_started/ended`, `phase_changed`, `phase_advance_requested`）
- 战斗结算（`damage_dealt`, `heal_applied`, `block_added/stripped`, `cards_drawn`）
- 探索流程（`narrative_continue_requested`, `event_choice_selected`, `shop_closed`, `node_entered`, `run_completed`, `run_failed`）

### 8.2 编排层 vs 效果层

- **编排层**（BattleController / ExplorationManager / TurnManager）— 状态机驱动、事件连接、生命周期
- **数据层**（CustomResources .tres）— 静态配置，所有内容编辑器可调
- **效果层**（Core/Effects/*.gd）— 执行单元，通过 BattleAPI 委托修改世界状态，不直接操作场景
- **组件层**（Core/Components/*.gd）— 挂在角色/敌人节点下的可重用逻辑（Life/Block/HandCard）
- **解析层**（Core/Resolver/）— SkillResolver 识别牌型 + 查技能 + 压栈；EffectStack LIFO 弹栈执行

### 8.3 数据驱动扩展模式

加新元素的最简路径：
- **新卡牌**：在 `Data/Cards/` 新建 .tres (CardData / 设置 special = CardSpecialData 配置触发序列)
- **新技能**：在 `Data/Skills/` 新建 .tres (Skill / 配置 effects: Array[ConfiguredEffect])
- **新状态**：在 `Data/Statuses/` 新建 .tres (StatusData / 配置 triggers / tick_decay / decays_caster_turn)
- **新敌人**：在 `Data/Enemies/` 新建 .tres (EnemyData)
- **新战斗**：在 `Data/Battles/` 新建 .tres (BattleConfig / 引用 EnemyData 列表)
- **新效果脚本**：继承 `BaseEffect`，实现 `execute(context)`，在 ConfiguredEffect 里引用 `effect_script_path`
- **新被动遗物**：继承 `RelicBase`，覆写 `_on_setup()` 连接 Events 信号（如嗜血护符）

### 8.4 跨脚本 preload 引用（关键）

`SkillResolver.gd` 顶部有 11 个 `const SKILL_XXX := preload(...)` 硬编码技能 .tres 引用，组成 `_skill_database` + `_single_skills` 字典。`SkillLibrary` / `DeckFactory` 同理 — **不依赖 `DirAccess.open("res://")`**（导出 exe 后不可靠），全部 preload 硬编码。

---

## 9. 集成测试

`tests/` 目录可 headless 跑（Godot CLI）：

```
godot.windows.opt.tools.64.exe --headless --path . res://tests/integration_status.tscn
godot.windows.opt.tools.64.exe --headless --path . res://tests/integration_skill_resolve.tscn
godot.windows.opt.tools.64.exe --headless --path . res://tests/e2e_combat_loop.tscn
```

`integration_status.tscn` 测试状态衰减（decays_caster_turn / tick_decay）；`integration_skill_resolve.tscn` 测试技能完整结算链；`e2e_combat_loop.tscn` 测试伤害→EffectStack→BattleAPI→信号全链路。

**注意**：`tests/*_damage_dealt` 的所有回调签名已加 `damage_type: String = "physical"` 参数（Godot 4 信号 connect 端必须匹配 emit arity，即使有默认值）。

---

## 10. 已知潜在问题 / 待完善

| 项 | 状态 | 说明 |
|---|---|---|
| 周目配置硬编码 | 待重构 | `RunManager._build_test_run_config()` 内代码建 10 节点，应迁到 `Data/Runs/demo_run.tres` |
| 大量日志 detail 模式 | 已优化 | `LogManager.MAX_ENTRIES=500` 截断，但 game_log.txt 会持续追加 |
| 移动端 / 手柄支持 | 未实现 | 当前仅键鼠（PC 优先） |
| 音效 / 音乐 | 未实现 | `BaseEffect.sound` 字段预留但未使用 |
| 遗物系统 | 仅 1 个示例 | BloodlustCharm 监听 damage_dealt 实现，可仿照扩展 |
| 卡牌 UI 拖拽/瞄准状态机 | 已实现 | `Scenes/CardUI/card_ui.gd` + `skill_token_state_machine` 等状态机模式 |
| 战斗中重新载入存档 | 行为已确认 | `RunManager.load_saved_run()` 会切到探索场景，丢弃当前战斗进度回到节点入口（预期） |
| 设置按钮 | 占位 | `SystemHUD._on_settings_button` 只打 log，未实现设置面板 |

---

## 11. 验证命令

**Headless 启动健康检查**（脚本编译是否干净）：
```
& "D:\En\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe" --headless --quit
```
预期：除 `4 resources still in use at exit` 外无任何 ERROR / Parse Error / Compile Error。

**存档位置**：`C:\Users\dears\AppData\Roaming\Godot\app_userdata\WvsC\save.json`

**游戏日志**：`D:\Creation\WvsC\game_log.txt`（持续追加，F2 LogPanel 只显示缓存内最近 500 条）

---

## 12. 本会话（2026-07-22）已完成工作汇总

| # | 改动 | 文件 |
|---|---|---|
| 1 | SystemHUD 改制：存档按钮 → 菜单按钮（F1）+ 3 选项（重新载入/主菜单/退出） | `Scenes/UI/system_hud.gd` / `.tscn` |
| 2 | InfoLabel 路径 bug 修复（`get_node_or_null` → `%InfoLabel` unique_name_in_owner） | 同上 |
| 3 | 存档系统牌堆/技能序列化重构：`DeckFactory.get_card_by_id` + `SkillLibrary` 新建 + `CharacterStats.export_save/load_from_save` 反序列化 | `Deck/deck_factory.gd`, `Core/Skills/skill_registry.gd`（新）, `Core/Character/character_stats.gd` |
| 4 | Array[Skill] 类型 bug 修复 | `Core/Character/character_stats.gd` |
| 5 | 中毒双结算 bug 修复（`_on_phase_changed` 跳过 TURN_START 阶段，不再重复触发 PERIODIC） | `Core/Status/status_component.gd` |
| 6 | 中毒层数 UI 不刷新 bug 修复（PERIODIC 衰减后发射 `statuses_changed` 信号） | `Core/Status/status_component.gd` |
| 7 | 中毒合并结算方案 A：Poison 走独立 DoT 路径（一次 stacks 点伤害 / 无视护甲 / 不吃 Strength/Vulnerable / 不触发荆棘/嗜血） | `Core/Effects/dot_damage_effect.gd`（新）, `Data/Statuses/poison.tres`, `Core/Status/status_component.gd` |
| 8 | Events.damage_dealt 信号加 damage_type 参数；BattleAPI 透传；所有监听者更新签名 | `Global/events.gd`, `Global/battle_api.gd`, `Battle/battle_controller.gd`, `Battle/relics/bloodlust_charm.gd`, `Core/Status/status_component.gd`, `tests/*.gd` |
| 9 | LogPanel 文字选中复制修复（RichTextLabel 加 selection_enabled=true 等） | `Scenes/UI/log_panel.tscn` |

---

## 13. 快速参考：常用 grep 目标

| 目标 | 模式 |
|---|---|
| 所有 Events 信号 | `signal\s+\w+` 在 `Global/events.gd` |
| 所有 BaseEffect 子类 | `extends.*base_effect\.gd` |
| 所有 StatusData .tres | `Data/Statuses/*.tres` |
| 所有 Skill 配置 | `Data/Skills/*.tres` |
| Autoload 单例引用 | `Run\.`, `BattleAPI\.`, `Events\.`, `Log\.`, `SaveManager\.`, `ChoiceService\.` |
| 当前回合阶段回调 | `func _on_turn_started` / `func _on_phase_changed` |

---

## 14. 联系人（实际无 — 此节占位供后续大模型填写）

无运维联系人；项目为个人项目。所有架构决策依据可在 `slay-the-spire-godot-framework.md`（草稿）和 `Docs/状态效果参数总表.md` 找到。