# WvsC — Demo 1.5 编程总结（交接文档）

> **文档用途**：让下一位 AI agent（或新加入的开发者）在**不改一行代码**的前提下，建立对当前工程完整、精确的心智模型：整体设计思路、每一条数据流、每个模块的职责与关键 API、数据资源清单、约定与坑、以及下一步该动哪里。
>
> **最后更新**：2026-10-16（对应 Demo 1.5.x 构建）
> **项目路径**：`D:\Creation\WvsC`
> **Godot 可执行**：`D:\En\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe`
>
> **本文档替代** `Docs/PROJECT_STATUS.md`（那是 2026-07-22 的旧版，缺少塔罗系统 / 怪物牌型机制 / 随机种子 / 右键切换牌型等内容，仅可作历史参考）。

---

## 0. 快速上手（先看这里）

```powershell
# 1) 编译健康检查（应当只有 "N resources still in use at exit" 之类的 WARNING，无 Parse/Compile Error）
& 'D:\En\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' --headless --path 'D:\Creation\WvsC' --quit

# 2) 导入资源（改了 .tres/.tscn 后建议先跑一次）
& 'D:\En\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' --headless --path 'D:\Creation\WvsC' --import --quit

# 3) 跑单个测试（务必加 --quit-after，否则解析错误时会挂起进程）
& 'D:\En\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' --headless --path 'D:\Creation\WvsC' --quit-after 3000 'res://tests/test_hold_destroy.tscn'
```

**阅读顺序建议**：§1 概览 → §4 核心流程（最重要）→ §5 你关心的那个模块 → §7 最近改动 → §9 约定与坑 → §10 待办。

---

## 1. 项目概览

| 项 | 值 |
|---|---|
| 项目名 | WvsC（法师大战克苏鲁） |
| 类型 | **扑克牌型驱动 + Roguelike 构筑卡牌**（类《杀戮尖塔》，核心差异见下） |
| 引擎 | Godot **4.7**（`config/features = ["4.7", "GL Compatibility"]`，GL Compatibility 渲染后端） |
| 语言 | GDScript（无 C#、无 GDExtension） |
| 主场景 | `res://Scenes/UI/main_menu.tscn`（**主菜单驱动流程**；autoload 阶段不自动开周目） |
| 分辨率 | 1920×1080，`stretch/mode = canvas_items`，`aspect = expand`，vsync = 2 |
| 存档 | `user://save.json`（实机：`%APPDATA%\Godot\app_userdata\WvsC\save.json`），**单槽位、纯自动、JSON** |
| 日志 | `Log` autoload；同时打印 stdout 与内存缓冲（上限 500 条）；F2 面板 |
| 现有构建 | `版本/Demo0.1 … Demo1.5.3`（`.exe` + `.pck` + `.console.exe`） |
| 代码规模 | 166 个 `.gd`、约 150 个 `.tres`、30 个测试脚本 |

### 1.1 核心玩法概念（理解这些才能读懂代码）

1. **扑克牌型触发技能**：玩家手牌是扑克牌，选牌组成牌型（单张/对子/三条/顺子/同花/葫芦/四条），每个牌型映射到一个 `Skill`，技能再由一组 `Effect` 结算。
2. **牌堆即生命**：不设传统 HP 池。玩家受到伤害时**从牌堆/手牌弃牌**抵消；**就绪牌堆抽空 = 战斗失败**。牌堆分三堆：`draw_pile`（就绪）/ `discard_pile`（弃牌）/ `destroyed_pile`（销毁，永久）。
3. **JQK 三类特殊牌**（`CardSpecialData`）：**持有型 hold**（在牌库中就持续生效）/ **被动型 trigger**（作为非单张牌型的一部分打出时额外触发）/ **主动型 active**（作为单张打出时可选择特殊技能）。外加**大小王**（独立系统，不进牌堆，左下角图标）。
4. **腐蚀（corrupted）**：被标记的牌不能用于组牌型；若参与牌型则效果减半；抽到腐蚀牌有额外弃牌惩罚；**回合结束时自动净化全部腐蚀**。
5. **塔罗牌（Tarot）驱动探索推进**：一关 = 一副 `TarotDeck`；玩家在**抽牌视图**中三选一（首抽 3 张，之后"保留候选 + 补抽 1 张"），选中的牌进入线性**路径**；牌分 **NODE 牌**（进入剧情/战斗/商店等节点链）与 **EFFECT 牌**（在原视图内直接结算，如"战车=跳过 3 张非剧情牌"）。
6. **怪物威势（might）+ 技能优先级**：怪物从**全场共享的 52 张 MonsterDeck** 抽 `might` 张牌，按技能的 `priority` 降序尝试凑牌型并依次结算；另有"时间条"到点触发不依赖牌型的触发型技能。
7. **随机种子（RunSeed）**：周目随机由种子驱动（塔罗洗牌），可在主菜单输入、F1 面板查看/复制、存档复现。

---

## 2. 顶层目录结构

```
D:\Creation\WvsC\
├── Art\                    美术资源
│   ├── simhei.ttf          （默认中文字体）
│   ├── Scene\              探索节点背景（hall/villager/sign/campfire/note...）
│   ├── Tarot\              塔罗卡面（back.png + 大阿尔卡那主图）
│   └── UI\                 菜单/战场底图、图标
├── Battle\                 战斗场景（编排层，非纯逻辑）
│   ├── battle.tscn         ★ 战斗场景根（BattleController, Node2D）
│   ├── battle_controller.gd 战斗总编排
│   ├── player_controller.gd  玩家战斗行为（抽牌/出牌/弃牌）
│   ├── enemy_controller.gd   单个怪物的抽牌/规划/执行/时间条/二阶段
│   ├── enemy.tscn / enemy.gd 单个怪物场景（Enemy_0、Enemy_1…）
│   ├── player_character.tscn 玩家战场形象（含 StatusBarUI）
│   ├── ai\                 ⚠ 遗留：EnemyAIBase / SimpleWeightAI（已被牌型机制取代，当前未使用）
│   └── relics\bloodlust_charm.gd  示例遗物（监听 damage_dealt 额外抽牌）
├── Core\                   纯逻辑核心（多数与场景树无关，可单测）
│   ├── Cards\              CardInstance / CardSpecialData / EffectSequence
│   ├── Character\          character_stats.gd（跨战斗持久角色状态，RefCounted）
│   ├── Choice\             通用异步选择服务（ChoiceService + Provider 模式）
│   ├── Combat\             MonsterDeck / EnemyTurnPlanner（Demo 1.4 新增）
│   ├── Components\         Life / PlayerLife / EnemyLife / Block / HandCard 组件
│   ├── Debug\              command_processor.gd（控制台指令）
│   ├── Effects\            BaseEffect + 19 个具体效果（伤害/治疗/护甲/状态/塔罗操控…）
│   ├── Pattern\            PatternEngine + PatternTypes（牌型识别）
│   ├── Resolver\           SkillResolver（牌型→技能→压栈）+ EffectStack（LIFO 结算）
│   ├── Rules\              DefeatRule（胜负判定）
│   ├── Run\                RunState（周目进度）+ RunSeed（种子工具）
│   ├── Skills\             skill_registry.gd（SkillLibrary：id → Skill .tres）
│   ├── Status\             StatusComponent + Status（状态系统）
│   ├── Tarot\              TarotState（塔罗运行时）+ TarotEffectExecutor（效果原语）
│   └── Turn\               TurnManager + Phase（回合/阶段枚举）
├── CustomResources\        所有 Resource 数据脚本（@export 字段 = 编辑器可配的策划表）
├── Data\                   .tres 配置数据（详见 §6）
├── Deck\                   DeckFactory（造牌/查牌）+ DeckManager（三堆）+ HandManager
├── Docs\                   PROJECT_STATUS.md（旧）+ 状态效果参数总表.md
├── Global\                 Autoload 单例：Events / BattleAPI / RunManager / SaveManager / Log / GameConfig
├── Scenes\
│   ├── Battle\             战斗 UI：victory_screen / time_bar_ui / global_time_bar_ui
│   ├── CardUI\             card_ui.gd/.tscn（单张手牌 UI）
│   ├── Exploration\        探索场景：exploration.tscn(manager) + narrative/choice/shop/settlement panel
│   │   └── TarotDraw\      ★ 塔罗抽牌视图（Demo 1.4 重做）
│   └── UI\                 战斗/全局 UI：main_menu / player_hud / hand_ui / skill_token_ui /
│                           enemy_card_bar / status_bar_ui / system_hud / log_panel / help_panel /
│                           situation_panel / choice_overlay / pile_ui / joker_panel / intent_ui ...
├── tests\                  headless 集成/单元测试（30 个脚本，24 个配套 .tscn）
├── 版本\                   导出的 exe/pck（Demo0.1 → Demo1.5.3）
├── 开发文档\               策划/设计文档 + PPT + 表格（详见 §6.4）
├── project.godot           ★ autoload 列表 / 主场景 / 渲染设置
├── slay-the-spire-godot-framework.md   项目起源设计草稿
├── game_err.txt / _e1.txt  ⚠ 无用的 grep 残留（可删）
└── Demo1.5.md              ← 本文档
```

### 2.1 Autoload 单例（`project.godot`，按注册顺序加载）

| 名称 | 脚本 | 职责 |
|---|---|---|
| `Events` | `Global/events.gd` | **全局事件总线**，约 65 个 signal；另有 `append_battle_log()` |
| `BattleAPI` | `Global/battle_api.gd` | 战斗委托层：伤害/治疗/护甲/抽牌的唯一写入口 |
| `ChoiceService` | `Core/Choice/choice_service.gd` | 通用异步选择服务（可注入 Provider 解耦 UI） |
| `RunManager` | `Global/run_manager.gd` | 周目生命周期 + 场景切换中枢 + 塔罗查询接口 + 种子接口 |
| `SaveManager` | `Global/save_manager.gd` | 单槽位 JSON 存档读写（`user://save.json`，`SAVE_VERSION = 2`） |
| `Log` | `Global/log_manager.gd` | 简略/详细日志 + 控制台指令 + 跨场景面板持有 |

> **注意**：这 6 个 autoload **均无 `class_name`**（避免与单例名冲突），只能通过名字访问（如 `Events.damage_dealt`）。而 `GameConfig` 是 `Resource`（有 class_name），当前**未注册为 autoload**。
>
> `Log._ready()` 用 `call_deferred("add_child", ...)` 把 LogPanel / HelpPanel / SituationPanel 挂到 root，实现跨场景持久 UI。

---

## 3. 架构分层与整体思路

### 3.1 六层结构

| 层 | 位置 | 特征 | 判据 |
|---|---|---|---|
| **编排层** | `Battle/`、`Scenes/Exploration/`、`Global/run_manager.gd` | 状态机 + 信号连接 + 生命周期；可操作场景树 | 会出现 `get_tree()`、`change_scene` |
| **组件层** | `Core/Components/` | 挂在实体节点下的可复用逻辑（Life/Block/HandCard/Status） | `extends Node`，靠 `setup()` 注入依赖 |
| **解析层** | `Core/Resolver/`、`Core/Pattern/` | 纯函数式：识别牌型、查技能、压栈、弹栈 | `extends RefCounted`，无场景依赖 |
| **效果层** | `Core/Effects/` | 最小执行单元；**不直接改世界状态，全部走 `BattleAPI`** | `extends BaseEffect`，有 `execute(context)` |
| **数据层** | `CustomResources/` + `Data/*.tres` | 静态配置，策划可在编辑器改；零代码加内容 | `extends Resource`，全是 `@export` |
| **表现层** | `Scenes/**`（UI 脚本） | 只读数据 + 发信号，不含规则 | 连 `Events.*` 信号刷新 |

### 3.2 设计原则（写代码时应当遵守）

1. **数据驱动**：新卡牌/技能/状态/敌人/战斗/塔罗牌都只建 `.tres`，不改代码（唯一例外：`SkillResolver._skill_database`、`DeckFactory.SPECIAL_CARDS`、`SkillLibrary.SKILLS`、`BattleController.STATUS_DATA_MAP`、`MainMenu.CAMPAIGNS` 需要在代码里加一行 `preload`，原因见 §9.2）。
2. **效果不碰世界状态**：所有伤害/治疗/护甲/抽牌都经 `BattleAPI`，保证顺序可追踪、信号可监听、修正可集中。
3. **信号解耦**：战斗/UI/卡牌之间不互相 `get_node`，统一经 `Events`。跨脚本查找组件用 `get_node_or_null("LifeComponent")` 相对路径 + **父节点回退**（`BattleAPI._find_component` 有示范，兼容 `EnemyUI → Enemy_0`）。
4. **Resource / RefCounted 分工**：`.tres` 原型**只读共享**；需要运行时状态就实例化（`CardData → CardInstance`、`StatusData → Status`、`EnemyData → EnemyController`）。**运行时绝不要修改 `.tres` 原型上的字段**（同进程内会污染所有引用者）。
5. **异步用协程**：`await` 贯穿 `choice_service` / `effect_stack.resolve_all()` / `enemy execute_action()` / 抽牌动画。**调用方必须 `await`**。

---

## 4. 核心流程（最重要的一章）

### 4.1 启动 → 主菜单 → 周目

```
启动 → main_menu.tscn (Scenes/UI/main_menu.gd)
  ├─「新游戏」→ 显示剧本面板（含"种子"输入框 + "随机"按钮）
  │    └─ 选剧本 → RunManager.start_new_demo_run(campaign, seed_input.text)
  │         ├─ _build_run_config_from_campaign(campaign)  # CampaignData → RunConfig（只取 stages 的 deck_path）
  │         ├─ CharacterStats.new() + init_from_data(campaign.character_data)
  │         ├─ RunState.new() + init(config)   # 洗第一关塔罗牌 → run_phase = AWAITING_TAROT_REVEAL
  │         └─ _transition_to_exploration()    # call_deferred(change_scene_to_file)
  └─「加载游戏」→ RunManager.load_saved_run()   # 有存档才可点
```

### 4.2 周目循环（塔罗抽牌视图驱动）

```
exploration.tscn (ExplorationManager)
  ├─ _ready：若 RunManager.get_last_battle_result() 非空 → 走 _on_battle_returned()
  │          否则 → _enter_current_phase()（按 run_phase 分派）
  │
  ├─ run_phase == AWAITING_TAROT_REVEAL
  │    └─ TarotDrawLayer.enter_idle() → 显示抽牌视图
  │         IdleState（0.4s 后自动）→ DrawingState → SelectingState → ResolvingState → …
  │         ├─ NODE 牌选中 → Events.tarot_node_selected(card_id, entry_node_id)
  │         │     └─ ExplorationManager 隐藏视图 → run_state.advance_to(entry_node_id) → _enter_current_node()
  │         └─ EFFECT 牌选中 → 视图内 TarotEffectExecutor 结算 →（命运之轮则转 EffectSelectingState）→ 回 IdleState
  │
  ├─ run_phase == IN_NODE
  │    └─ _enter_current_node()：自动存档 → 设背景 → on_enter_effect → completion_flags → 按类型分发
  │         NarrativeNode → NarrativePanel；玩家点"继续" → _advance_to(next_node_id)
  │         ChoiceNode    → ChoicePanel；选择 → effect/sets_flags/操控 → _advance_to(option.next_node_id ?? node.next_node_id)
  │         BattleNode    → RunManager.start_battle(node)（切到 battle.tscn）
  │         ShopNode      → ShopPanel；"离开" → _advance_to(next_node_id)
  │         SettlementNode→ SettlementPanel
  │
  ├─ 节点链走到组末时 next_node_id = "$tarot_reveal" → consume_current() → 回到 AWAITING
  ├─ 关末牌 next_node_id = "$stage_end" → 下一关 start_stage()（末关则 COMPLETE）
  └─ "$run_end" / 无牌可抽 → run_phase = COMPLETE → Events.run_completed → RunManager.end_run()
                                                                   （删除存档 → 回主菜单）
```

**三个塔罗指令**（`RunState._handle_tarot_directive`，以 `$` 开头即视为指令，不当作节点 id）：

| 指令 | 语义 |
|---|---|
| `$tarot_reveal` | 当前牌"消化"完（`consume_current()`），回到等待抽牌 |
| `$stage_end` | 推进到下一关（`current_stage_index + 1` → `start_stage`）；已是末关则周目结束 |
| `$run_end` | 直接结束周目 |

### 4.3 战斗回合生命周期 ★（Demo 1.5 的关键改动在这里）

```
Battle/battle.tscn (BattleController._ready)
  → defeat_rule = new; 连接 Events（见 §5.2.1）
  → _init_choice_service()    # 实例化 choice_overlay + 安装 UIChoiceProvider
  → start_battle()
       0a. battle_config：优先 RunManager.get_pending_battle_config()，否则 DEFAULT = boss_tentacle.tres
       0b. character_stats：优先 RunManager.character_stats，否则新建 init_from_data(merlin.tres)
       0c. PlayerHUD.setup_jokers(...)
       1.  player_controller.init_deck(draw, discard, destroyed)   # 三堆都从 character_stats 带过来（跨战斗持久）
       2.  _init_player_components()   # 注入 BattleAPI + 挂 Life/Block/Status/HandCard 组件
       3.  _monster_deck = MonsterDeck.new(); _spawn_enemies(battle_config.enemies)
       4.  refresh_hold_effects()      # 持有型 JQK 生效（可重算）
       5.  _apply_pre_battle_statuses()# 跨战斗持久的前置状态（如女祭司的闪避）
       6.  turn_manager.start_player_turn()

TurnManager.start_player_turn()
  ├─ turn_number += 1; current_phase = TURN_START
  ├─ Events.turn_started.emit(PLAYER)
  │     ├─ StatusComponent._on_turn_started(PLAYER)
  │     │     ├─ _decay_caster_statuses(PLAYER)   # caster_side 匹配者 -1 层
  │     │     └─ if owner_side == PLAYER: _on_periodic_event("turn_start")   # 中毒等在携带者回合结算
  │     ├─ EnemyController._on_turn_started(PLAYER) → 直接 return（只处理 ENEMY）
  │     └─ BattleController._on_turn_started(PLAYER) → await _plan_enemy_turns()   # ★ Demo 1.5
  │           └─ 按 battle_config.get_action_order() 串行 await ctrl.plan_turn()
  │                 plan_turn()：begin_turn(might) 生成威势格 → 逐张抽牌填格（0.12s/张）
  │                            → EnemyTurnPlanner.plan(hand, skills) → bar.show_plan("A → B")
  │                            → 高亮第一个牌型 + 显示首个技能名
  └─ advance_phase() → phase_changed(TURN_START) → PlayerController._on_phase_changed(TURN_START)
        → 重置 non_single_used_this_turn → emit phase_advance_requested → 下一阶段

阶段推进顺序（Phase.PLAYER_PHASE_ORDER）：
  TURN_START → DRAW → PLAY → DISCARD → TURN_END → (玩家回合结束)

  DRAW    ：PlayerController 计算抽牌数 = base + vigor - fraying → draw_cards() → 腐蚀惩罚检查
            → phase_advance_requested
  PLAY    ：本次交互的唯一等待点（玩家选牌 / 拖拽技能 token / 按 E 或"结束回合"）
  DISCARD ：上限 = base_max_hand_size - pressure(+♦J +1)；超限则 emit discard_limit_set 等玩家弃牌，
            弃够后自动 phase_advance_requested；无需弃牌则直接推进
  TURN_END：_cleanse_all_corruption()（清全部腐蚀） → phase_advance_requested
            → TurnManager._perform_phase_advance() 发现下一阶段为 -1
            → Events.turn_ended(PLAYER)

BattleController._on_turn_ended(PLAYER)
  ├─ turn_manager.start_enemy_turn()      # current_side = ENEMY; emit turn_started(ENEMY)
  │     └─ EnemyController._on_turn_started(ENEMY)：advance_time_bar()，到点则记 _pending_time_bar_skill
  └─ _start_enemy_turn_sequence()（协程）
        await process_frame
        按 action_order 遍历 → await ctrl.execute_action()
          execute_action()：
            ① 守卫（_is_acting / 已死亡 → _discard_planned_hand 并返回）
            ② 兜底：若 _has_plan 为 false（异常情况）则 await plan_turn()
            ③ 时间条技能（_pending_time_bar_skill）优先执行
            ④ 遍历 _planned_plan：highlight_pattern → show_skill_name → 0.45s → 结算技能 → consume_pattern
            ⑤ 未打出的手牌一并 discard 回 MonsterDeck
            ⑥ bar.end_turn()，清空计划，_broadcast_intent()，emit enemy_action_completed
        → 全部敌人执行完 → turn_manager.start_player_turn()   # 进入下一轮（又会触发 plan_turn）
```

**要点**：怪物**抽牌+规划发生在玩家回合开始**（玩家能提前看到"计划：腐蚀之触 → 深海低语" + 威势格），**出招执行发生在玩家回合结束后的敌方回合**；时间条技能不参与抽牌，只在执行阶段串行插入。

### 4.4 出牌结算链（牌型 → 技能 → 效果栈 → BattleAPI）

```
玩家选牌（Scenes/UI/hand_ui.gd）
  ├─ 每次点击 → detect_all(selected) → _pattern_candidates（降序）＋ _candidate_index
  │     ↳ Events.pattern_updated / pattern_candidates_updated（SkillTokenUI 记录候选）
  │     ↳ 右键 token：候选 >= 2 → Events.pattern_toggle_requested（HandUI 循环切换索引）
  │        否则若是主动型单张 → Events.skill_toggle_requested（特殊 ↔ 通用）
  └─ Events.skill_preview_updated(pattern, skill_name, target_type, cards) → SkillTokenUI 显示"点击/拖拽施放"

SkillTokenUI 施放（点击 或 拖拽到敌人）
  → Events.skill_cast_requested(cards, target_context)   # target_context 含 pattern_type / use_special / enemy_target
  → PlayerController.request_skill_cast(cards, target_context)
       ├─ 阶段校验（必须处于 PLAY）
       ├─ 腐蚀检查（含腐蚀牌 → context.corruption_penalty = true）
       ├─ pattern_type：优先取 target_context.pattern_type，否则 pattern_engine.detect(cards)
       ├─ 抑制检查（suppress > 0 时禁止非单张牌型）
       ├─ 非单张牌型每回合限一次（non_single_used_this_turn）
       ├─ 主动型单张 && use_special → _execute_active_skill()（跳过通用技能）
       └─ await skill_resolver.resolve_played_cards(cards, pattern_type, resolve_context)

SkillResolver.resolve_played_cards()
       ├─ emit skill_resolve_started
       ├─ skill = get_skill_for_pattern(pattern_type, cards)   # 单张按花色；其他查 _skill_database
       ├─ targets = _resolve_targets(target_type)              # self/player/single_enemy（无目标自动选第一个活敌）/all_enemies
       ├─ effects = skill.create_effects()                     # ConfiguredEffect(script_path + params) → BaseEffect 实例
       ├─ 被动型 JQK：非单张时 _collect_passive_trigger_effects → before/after
       ├─ 压栈顺序（LIFO，后压先弹）：
       │     push(after_effects) → push(主技能 effects，逆序) → push(before_effects)
       │     期望执行顺序 = before → 主技能 → after
       ├─ await effect_stack.resolve_all()                     # while 弹栈 → await effect.execute(ctx)
       └─ emit skill_resolved / skill_resolve_finished，返回结构化 results

EffectStack.resolve_all()
       while not _stack.is_empty():
           若超过 MAX_RESOLVE_DEPTH = 1000 → 警告 + 清栈
           entry = pop_back(); await entry.effect.execute(entry.context)
       （协程：支持结算中动态压入的连锁效果；所有调用方必须 await）
```

### 4.5 状态系统（衰减 / 触发）

```
StatusData(.tres) ──create_instance(stacks)──▶ Status(运行时：current_stacks / caster_side / decay_delay / source_id)
     │                                                  │
     └── triggers: Array[StatusTrigger]                  └── 挂在 StatusComponent._statuses（一个实体一个组件）

StatusTrigger.trigger_type：
  PERIODIC — 按 event_name（"turn_start" / "draw_phase" / "play_phase" / "discard_phase" / "turn_end"）被 StatusComponent 遍历
  REACTIVE — 按 signal_name（damage_dealt / heal_applied / cards_drawn）预连接，事件触发时执行
  MANUAL   — 外部调用 trigger_manual(trigger_id)，触发后状态被消耗移除

衰减两条互斥路径：
  decays_caster_turn = true → 在【释放者】回合开始 -1 层（caster_side 匹配；caster_side = -1 退化为"携带者自己回合"）
                              decay_delay > 0 时先扣 delay、跳过本次衰减（用于"战斗开始施加的 buff"保护）
  tick_decay  > 0          → 在 PERIODIC 触发【之后】额外减 N 层（中毒机制），归零则移除
  永久状态                 → decays_caster_turn = false 且无 PERIODIC trigger（如 strength / avalon_protection / berserk）

DoT 合并路径：若 PERIODIC trigger 的 effects 全是 DotDamageEffect → 只压 1 个实例，context.status_stacks 作倍率
             （避免 5 层中毒被拆成 5 次独立伤害并 5 次触发被动）
```

### 4.6 玩家受伤：三选一弃牌（本作"生命"的实现）

```
敌方技能 → PlayerDamageEffect.execute() → await BattleAPI.player_take_damage_async(source, amount)
   ├─ 护甲吸收（BlockComponent.absorb_damage，同步，先于选择）
   └─ 委托 HandCardComponent.absorb_damage_async(source, remaining)：
        算三个堆的存量 → 若【手牌/就绪堆/弃牌堆】任一 >= amount 则可选，否则 → player_died → 战斗失败
        一级选择（ChoiceService，"single"）：弃手牌 / 弃就绪堆 / 销毁弃牌堆（永久）
        二级选择：手牌 → hand_select（手牌区点选）；弃牌堆 → overlay（弹窗列表）
        压入对应 Effect（DiscardCardsEffect / DiscardFromDrawEffect / DestroySelectedEffect）→ resolve_all()

非交互路径（DoT/中毒/测试）：DamageEffect/DotDamageEffect 打到玩家 → BattleAPI.deal_damage(_ignore_block)
   → PlayerLifeComponent.take_damage() → 自动弃 N 张手牌（不走选择）
   ⚠ 注意：PlayerLifeComponent.is_dead() 恒返回 false —— 玩家"死亡"只由 HandCardComponent 在无堆可承受时触发。
```

### 4.7 存档与恢复

```
触发点（纯自动，无手动存档）：
  进入探索节点  → ExplorationManager._enter_current_node()：stage_index += 1 → SaveManager.save_game()
  进入战斗节点  → RunManager.start_battle()：save_game()（保存的是"战斗开始前"状态）
  周目结束      → RunManager.end_run()：delete_save()

save.json（save_version = 2；版本不匹配或 JSON 解析失败 → 自动删档并当作无存档）
  {
    "save_version": 2,
    "timestamp": "...",
    "run_config_id": "...",
    "run_state": { run_phase, current_node_id, visited_node_ids, run_seed, run_seed_text, tarot_state{...} },
    "character_stats": { character_id, current_hp, max_hp, draw_pile[], discard_pile[], destroyed_pile[],
                         skills[], base_cards_per_turn, base_max_hand_size, modifiers{}, gold, relics[],
                         flags[], statistics{}, stage_index, loop_count, pre_battle_statuses[] }
  }

序列化难点与解法：
  牌堆（CardInstance = Resource 子类，JSON 存不了）→ [{"id","corrupted","instance_id"}]
       读档：DeckFactory.get_card_by_id(id) 查回 CardData → CardInstance.from_template() 重建（保留 corrupted/instance_id）
  技能（Skill = 纯静态 .tres）→ [{"id"}]，读档：SkillLibrary.get_skill_by_id(id)
  大小王 → 不入存档，由 init_from_data(merlin.tres) 重建（角色运行时不会换王）

读档流程：RunManager.load_saved_run()
  1. _build_run_config_from_campaign(GATE_OF_BOUNDARY_CAMPAIGN)
  2. run_state = new; run_state.run_config = config; run_state.load_from_save(save["run_state"])
  3. character_stats = new; init_from_data(config.character_data)（先建基础引用）
  4. character_stats.load_from_save(save["character_stats"])（再覆盖所有可序列化字段）
  5. _transition_to_exploration()
```

> **坑**：`SaveManager.restore_from_save()` 是**死代码**（内部 `_build_run_config()` 直接 `return null`）。真正路径是 `RunManager.load_saved_run()`，别误用。

### 4.8 通用异步选择（ChoiceService + Provider）

```
ChoiceService.request_choice(request) -> await provider.request_choice(request)
  request：{ title, prompt, mode:"single"|"multi", min, max, cancelable, ui?, options:[{id,label,desc,enabled,payload}] }
  result ：{ cancelled: bool, ids: Array[String], payloads: Array }

Provider 实现：
  UIChoiceProvider（游戏）  按 request.ui 路由：
      "overlay"（默认）→ ChoiceOverlay 弹窗列表
      "hand_select"    → HandUI.select_cards_async(min, max, prompt)（手牌区点选高亮）
  AutoChoiceProvider（测试）策略 "first_enabled" / "by_id"（forced_ids 队列），并记录 request_log
  ⚠ 一次只处理一个请求：_busy 期间重入会直接返回 cancelled
安装点：BattleController._init_choice_service()（每次战斗重新安装）；测试里手动 install_provider(AutoChoiceProvider)
```

## 5. 各模块实现细节

### 5.1 Global（Autoload）

#### 5.1.1 `Events`（`Global/events.gd`）

按主题分组列出全部信号（照抄源码，参数即 emit 签名）：

**卡牌交互**
`card_drag_started(card_ui)` / `card_drag_ended(card_ui)` / `card_aim_started(card_ui)` / `card_aim_ended(card_ui)` /
`card_played(card)` / `skill_resolve_started(cards: Array, pattern_type: int)` /
`skill_resolved(pattern_type: int, skill_name: String, total_damage: int, cards: Array)` /
`skill_resolve_finished(cards: Array, pattern_type: int, results: Array)` /
`card_selected(card)` / `card_unselected(card)` / `play_cards_requested(cards: Array)` /
`discard_cards_requested(cards: Array)` / `discard_limit_set(count: int)` / `sort_hand_requested` /
`skill_preview_updated(pattern_type: int, skill_name: String, target_type: String, cards: Array)` /
`skill_toggle_requested` / `skill_cast_requested(cards: Array, target_context: Dictionary)` /
`pattern_updated(pattern_type: int, pattern_text: String)` / `pattern_candidates_updated(candidates: Array)` /
`pattern_toggle_requested` / `card_tooltip_requested(card)` / `tooltip_hide_requested`

**玩家流程**
`player_hand_drawn` / `player_hand_discarded` / `hand_changed(cards: Array)` /
`hand_selection_started(prompt: String, min_count: int, max_count: int)` /
`hand_selection_count_changed(current: int, min_count: int, max_count: int)` / `hand_selection_confirm_pressed` /
`hand_selection_ended` / `player_turn_ended` / `player_died`

**牌堆**
`card_drawn(card)` / `draw_failed` / `card_discarded(card, reason: String)` /
`deck_count_changed(draw_count: int, discard_count: int)` / `destroy_count_changed(count: int)` / `card_destroyed(card)`

**敌人**
`enemy_intent_changed(enemy_index: int, action: String, value: int)` / `enemy_action_completed(enemy, enemy_index: int)` /
`enemy_turn_ended` / `enemy_died(enemy_index: int)` / `enemy_time_bar_changed(enemy_index: int, position: int)` /
`enemy_time_bar_triggered(enemy_index: int, skill_id: String)`

**回合/阶段**
`turn_started(side)` / `turn_ended(side)` / `phase_changed(phase)` / `phase_advance_requested`

**战斗结果 / BattleAPI 委托**
`battle_over_screen_requested(text: String, type)` /
`damage_dealt(source: String, target: String, amount: int, final_amount: int, damage_type: String)` /
`heal_applied(amount: int, actual: int)` / `block_added(target: String, amount: int)` /
`block_stripped(target: String, amount: int)` / `cards_drawn(count: int)`

> `damage_type` 约定：`"physical"`（攻击伤害：吃护甲/Strength/Vulnerable/flat_reduction，**触发**荆棘/嗜血）、
> `"poison"`/`"burn"`/`"bleed"`（DoT：无视护甲与一切修正，**不触发**荆棘/嗜血）、`"force"`（力场：无视护甲）。

**日志** `battle_log_appended(message: String)`；配套 `append_battle_log(message, category)` → 转发 `Log.s()`。
category 常用：`TURN / HAND / SKILL / STATUS / DAMAGE / DEATH / RESULT / SYSTEM / TAROT`。

**探索**
`narrative_displayed(text, title, speaker)` / `narrative_continue_requested` / `node_entered(node_id)` /
`run_completed` / `run_failed` / `gold_changed(amount)` / `battle_returned(result)` /
`event_choice_presented(node_id)` / `event_choice_selected(index)` / `shop_opened(node_id)` / `shop_closed`

**塔罗（旧路径 Demo 1.1，部分已不用）**
`tarot_card_revealed(card_id, stage_index)` / `tarot_ready_to_enter_node(card)` /
`tarot_deck_initialized(stage_index, card_count)` / `tarot_deck_shuffled(stage_index)` /
`tarot_card_consumed(card_id)` / `tarot_manipulation_applied(manipulation_type, target_card_id)` /
`tarot_stage_completed(stage_index)` / `tarot_pile_clicked`

**塔罗抽牌视图（Demo 1.4，当前主路径）**
`tarot_view_shown` / `tarot_draw_started(is_first_draw: bool)` / `tarot_choices_ready(choices: Array)` /
`tarot_choice_selected(card_id: String)` / `tarot_path_updated(path_ids: Array)` /
`tarot_effect_resolved(card_id: String)` / `tarot_node_selected(card_id: String, entry_node_id: String)`

#### 5.1.2 `BattleAPI`（`Global/battle_api.gd`）

依赖注入：`register_player_controller(pc)` / `register_deck_manager(dm)`（`BattleController._init_player_components()` 调用）。

| 方法 | 行为 |
|---|---|
| `deal_damage(source, target_node, amount, damage_type="physical") -> int` | ① 闪避检查（`divine_shield` 消耗 1 层，完全免疫）② 护甲吸收 ③ `LifeComponent.take_damage` ④ emit `damage_dealt` |
| `deal_damage_ignore_block(source, target_node, amount, damage_type="force") -> int` | 同上但跳过护甲（DoT / 力场） |
| `player_take_damage_async(source, amount) -> int` | 护甲吸收（同步）→ `await HandCardComponent.absorb_damage_async`（三选一弃牌）→ emit；**调用方需 await** |
| `heal(amount, context={}) -> int` | 从**弃牌堆最底（最早进入）**取 N 张，洗混后放回就绪牌堆底部；emit `heal_applied` |
| `add_block(target_node, amount) -> int` / `strip_block(target_node, amount) -> int` | 经 `BlockComponent`；emit `block_added` / `block_stripped` |
| `draw_cards(count, context={}) -> int` | 委托 `PlayerController.draw_cards()` |

内部：`_find_component(parent, node_name)`（先自身，再父节点回退）；`_get_events()` 通过
`Engine.get_main_loop().root.get_node("Events")` 取总线（**脚本里不直接写 `Events.`，规避注册顺序问题**）。

#### 5.1.3 `RunManager`

- 持有 `run_state: RunState`、`character_stats: CharacterStats`（跨场景持久）、`_pending_battle_node`、`_last_battle_result`。
- 生命周期：`start_new_run(config)` / `start_new_demo_run(campaign=null, seed_text="")` / `load_saved_run()` / `end_run()`。
- 场景切换：`_transition_to_exploration()` / `_transition_to_main_menu()` / `start_battle(node)` / `on_battle_resolved(result)`
  —— 全部用 `call_deferred("_do_change_scene", path)` 延后执行。
- 奖励发放：`_grant_battle_rewards(node)`（仅胜利）→ `rewards_gold` + `rewards_cards`（`CardInstance.from_template` → `add_card_to_draw_pile`）+ `rewards_random_card_pool` 随机 1 张 + `add_stat("battles_won")`。
- 塔罗接口：`get_current_stage()` / `reveal_next_tarot()`（**LEGACY**，新视图不用）/ `get_current_tarot_card()` / `find_tarot_card_anywhere()` / `get_pending_deck_count()` / `get_revealed_deck_cards()` / `is_current_stage_complete()` / `execute_manipulations(effects, source_id)`。
- 种子接口：`roll_seed()` / `get_current_seed_text()` / `get_current_seed()`。
- 配置构建：`_build_run_config_from_campaign(campaign)`（`_build_test_run_config()` 是旧别名）。
- 常量：`GATE_OF_BOUNDARY_CAMPAIGN = preload("res://Data/Campaigns/gate_of_boundary.tres")`。

#### 5.1.4 `SaveManager`

`SAVE_PATH = "user://save.json"`、`SAVE_VERSION = 2`。
`save_game() -> bool`（需 `run_state` 与 `character_stats` 均非空）/ `load_game() -> Dictionary`（版本不符或 JSON 坏 → `delete_save()` + `{}`）/ `has_save()` / `delete_save()`。
（`restore_from_save()` 为死代码。）

#### 5.1.5 `Log`

`Log.s(msg, category)`（简略：进面板 + print）/ `Log.d(msg)`（详细：print）/ `Log.s_batch` / `flush_batch` / `flush_all_batches` /
`Log.command(text)`（控制台指令 → `CommandProcessor.execute(text, ctx)`，ctx 由 `Log.register_command_context(self)` 注册，`BattleController._ready` 中注册）。
`MAX_ENTRIES = 500`（超出裁最旧）。面板：F1 系统菜单 / F2 日志 / F3 帮助 / F5 情况。

#### 5.1.6 `GameConfig`（Resource，**未注册 autoload**）

`cards_per_turn=5` / `max_hand_size=8` / `starting_deck_size=40` / `patterns_per_turn=1` / `singles_per_turn=-1` /
`lose_on_empty_draw=true` / `starting_block=0` / `reset_block_each_turn=false`。
**运行时不读它**——抽牌数/手牌上限走 `CharacterData → CharacterStats`。

### 5.2 Battle

#### 5.2.1 `BattleController`（`Battle/battle_controller.gd`，`battle.tscn` 根，Node2D）

`_ready` 连接：`turn_ended` / `player_turn_ended` / `phase_advance_requested` / `draw_failed` /
`battle_over_screen_requested` / `damage_dealt` / `card_destroyed` / `turn_started`。

| 成员/方法 | 说明 |
|---|---|
| `character_stats` / `battle_config` | RunManager 注入；缺省回退 `merlin.tres` / `boss_tentacle.tres` |
| `defeat_rule` | `DefeatRule` 实例 |
| `_enemy_controllers: Array[EnemyController]` | 按 `Enemy_0..N` 顺序 |
| `_monster_deck: MonsterDeck` | **全体怪物共享的 52 张牌堆**，创建一次注入所有 EnemyController |
| `is_battle_over` | 战斗结束标志（所有回调先判它） |
| `HOLD_SOURCE_PREFIX = "hold:"` | 持有型状态来源前缀 |
| `_hold_refresh_pending` | 同帧多次销毁合并为一次刷新 |
| `start_battle()` | 见 §4.3 |
| `_spawn_enemies(datas)` | 实例化 `enemy.tscn` → `Enemy_i` → 位置 `battle_config.get_enemy_position(i)` → 注入 `EnemyLifeComponent`(max_hp/enemy_index)/`BlockComponent`/`StatusComponent`(ENEMY) → `ctrl.setup(data, i, _monster_deck, player_controller)` |
| `_init_player_components()` | `BattleAPI.register_*` → 玩家挂 `PlayerLifeComponent`/`BlockComponent`/`StatusComponent`(PLAYER)/`HandCardComponent` → `StatusBarUI.setup(player_controller)` |
| `refresh_hold_effects()` | **可重算的持有型效果**：清 `hold:` 前缀状态 → 重置 `bonus_damage/bonus_heal` → 扫【就绪 + 弃牌】（**销毁不算**）→ ♠J∈库 → `bonus_damage += 1`；♥J∈库 → `bonus_heal += 1`；其他 `special.has_hold()` 的牌把 `hold_sequence` 压栈（context 带 `status_source_id = "hold:" + cd.id`、`decay_delay = 1`） |
| `_on_card_destroyed(_card)` | → `call_deferred("_deferred_refresh_hold_effects")`（**不在效果栈内重入结算**） |
| `_apply_pre_battle_statuses()` | 每次战斗开始按 `character_stats.pre_battle_statuses` 施加（`STATUS_DATA_MAP` 映射 id → `.tres`；未知 id 警告跳过；`decay_delay = 1`） |
| `_on_turn_started(side)` | **仅 PLAYER** → `await _plan_enemy_turns()` |
| `_plan_enemy_turns()` | 按 `action_order` 串行 `await ctrl.plan_turn()` |
| `_start_enemy_turn_sequence()` | 见 §4.3（`await process_frame` → 逐敌 `execute_action()` → `start_player_turn()`） |
| `_on_damage_dealt(...)` | 只处理 `target` 以 `"Enemy_"` 开头的伤害 → 每 10 点伤害推进 3 格时间条（`ctrl.adjust_time_bar`） |
| `_on_battle_over_screen_requested(text, _type)` | 置 `is_battle_over` → 手牌塞弃牌堆 → `character_stats.sync_after_battle(deck_manager)` → `call_deferred("_show_victory_screen", ...)` |
| `_unhandled_input` | `MANUAL_TEST_MODE = true` 时按 `E` = 结束出牌阶段 |

`STATUS_DATA_MAP` 的 id 与 `Data/Statuses/` 的 11 个 `.tres` 一一对应：
`thorns / poison / berserk / avalon_protection / pressure / suppress / fraying / strength / vigor / vulnerable / divine_shield`。

#### 5.2.2 `PlayerController`

子系统：`deck_manager` / `hand_manager` / `pattern_engine` / `skill_resolver`（内含 `EffectStack`）。
连接：`card_selected` / `card_unselected` / `play_cards_requested` / `skill_cast_requested` / `discard_cards_requested` / `phase_changed` / `sort_hand_requested`。

| 关键点 | 说明 |
|---|---|
| `set_character_stats(stats)` | 注入跨战斗状态；`get_cards_per_turn()` / `get_max_hand_size()` 优先读它 |
| `_on_phase_changed(phase)` | 阶段总驱动：TURN_START 重置非单张次数并立即推进；DRAW 算抽牌数（+vigor / -fraying，fraying 抽完移除）；PLAY 空转；DISCARD 算上限（-pressure / +♦J）并按需 `discard_limit_set`；TURN_END 净化全部腐蚀 |
| `draw_cards(n)` | 逐张 `deck_manager.draw_card()`（空 → `draw_failed` → 失败）；emit `player_hand_drawn`；再跑 `_check_corruption_draw_penalty()`（手牌有腐蚀牌 → 额外弃 1 张非腐蚀牌） |
| `request_skill_cast(cards, target_context)` | §4.4 的核心；非单张每回合一次；`_has_required_target` 校验 `single_enemy` 是否给了 `enemy_target` |
| `_execute_active_skill(card, ctx)` | 主动型单张走 `special.active_sequence`，目标由 `_resolve_active_targets`（`enemy_target` 或自身） |
| `_on_discard_cards_requested(cards)` | 仅在 DISCARD 阶段生效；弃够 → `phase_advance_requested`，否则重发 `discard_limit_set` |
| `_has_card_in_deck(card_id)` | **只扫就绪 + 弃牌**（销毁不算）——♦J / ♥Q 等"在库即生效"判据 |
| `get_effect_stack()` / `get_hand_manager()` | 对外暴露 |

#### 5.2.3 `EnemyController`（`Battle/enemy_controller.gd`）★ Demo 1.5 重点

状态：`_data` / `_enemy_index` / `_monster_deck` / `_player_controller` / `_effect_stack` /
时间条（`time_bar_active/position/start/tick/skill_id` / `_pending_time_bar_skill`）/
计划（`_planned_plan` / `_planned_hand` / `_has_plan` / `_planning`）/ 二阶段（`_phase_two_activated`）。

`setup(data, index, monster_deck, player_controller)`：通知 `EnemyUI.set_enemy_index` → 初始化时间条（`time_bar_start >= 0` 才启用）→ 监听 `LifeComponent.hp_changed` → 连 `Events.turn_started` / `Events.enemy_died` → `call_deferred("_broadcast_initial_intent")`（只播 `("might", data.might)`，因为抽牌随机无法预告具体招）。

| 方法 | 行为 |
|---|---|
| `plan_turn()`（协程） | 守卫（`_has_plan` / `_planning` / 已死 / 无牌堆）→ `_planning = true` → `bar.begin_turn(might)` → `_monster_deck.draw(might)` → 逐张 `await bar.add_card(c)` + 0.12s → `EnemyTurnPlanner.plan()` 存 `_planned_plan`/`_planned_hand`/`_has_plan = true` → 拼 `"A → B"` 文本 `bar.show_plan()` → `highlight_pattern(第一个牌型)` + `show_skill_name(首个技能名)` → `Log.s("…的行动计划：…", "TURN")` → `_planning = false` |
| `execute_action()`（协程） | 守卫 → 已死则 `_discard_planned_hand()` 返回 → 无计划则兜底 `await plan_turn()` → `_is_acting = true` + `action_delay_seconds`(默认 0.3) → 先执行 `_pending_time_bar_skill` → 遍历 `_planned_plan`：`highlight_pattern` → `show_skill_name` → 0.45s → `_execute_skill` → `consume_pattern` → 未打出牌一并 `_monster_deck.discard()` → `bar.end_turn()` → 清计划 → `_broadcast_intent()` → emit `enemy_action_completed` |
| `_execute_skill(skill, cards)` | `skill.create_effects()` → 逆序压入自己的 `_effect_stack` → `await resolve_all()` |
| `_build_context(skill, cards)` | `{targets, source:"enemy_N", source_node: 敌人节点, caster_side: ENEMY, player_controller, deck_manager, hand_manager, effect_stack, enemy_controller}` |
| `_resolve_targets(target_type)` | `SELF → [自己]`；`PLAYER → [player_controller]` |
| `_on_turn_started(side)` | 仅 ENEMY：`advance_time_bar()`（到点则记 `_pending_time_bar_skill`，**不在信号回调里直接执行**，避免与行动序列并发抢玩家的受伤选择） |
| `advance_time_bar()` / `adjust_time_bar(amount)` | 减 `tick` / 被外部推进；`<= 0` 则复位并 `emit enemy_time_bar_triggered` |
| `_on_hp_changed` / `_activate_phase_two()` | HP 比例 ≤ `phase_two_hp_ratio` → 二阶段：日志 + 时间条 `tick += phase_two_time_bar_growth` |
| `_on_enemy_died(index)` | 匹配自身 index → `_discard_planned_hand()` + `bar.hide_bar()` |

#### 5.2.4 `DefeatRule`（`Core/Rules/defeat_rule.gd`）

监听 `player_died` / `enemy_died` / `draw_failed`。`set_enemy_count(n)`；`_on_enemy_died` 累计 `_dead_enemy_indices`，全灭 → `_emit_win_once()`；
玩家死或抽牌失败 → `_emit_lose_once()`。另有 `force_win()` / `force_lose(reason)`。

#### 5.2.5 遗留（当前**未被引用**）

`Battle/ai/enemy_ai_base.gd`（`decide_action(context) -> "attack"/"defend"`）与 `Battle/ai/simple_weight_ai.gd`（按 `turn_index` 取模的确定性权重）——
"攻击/防御权重 AI"时代的产物，`EnemyData` 里已无 `ai_attack_weight` 等字段，**可安全删除**。

#### 5.2.6 遗物

`Core/relic_base.gd`（`RelicBase extends Node`，`setup(stack)` → `_on_setup()` 连信号）；
`Battle/relics/bloodlust_charm.gd`：监听 `damage_dealt`，`damage_type == "physical"` 且 `final_amount >= 3` → 压入 `DrawEffect(1)`。
**当前没有挂载点**（`character_stats.relics` 只是个 `Array`，无实例化流程）——做遗物系统需补"实例化 + `setup(effect_stack)`"。

### 5.3 Core（纯逻辑）

#### 5.3.1 Turn

`Phase`（`Core/Turn/phase.gd`）：
```gdscript
enum Side { PLAYER, ENEMY }
enum PlayerPhase { TURN_START, DRAW, PLAY, DISCARD, TURN_END }
const PLAYER_PHASE_ORDER: Array[PlayerPhase] = [TURN_START, DRAW, PLAY, DISCARD, TURN_END]
static func next_player_phase(current) -> int      # 末阶段返回 -1
```

`TurnManager`（Node）：
- 状态：`current_side` / `current_phase` / `turn_number`（从 1 开始） / `min_phase_duration_seconds = 0.3`。
- `start_player_turn()`：`turn_number += 1` → `current_phase = TURN_START` → `emit turn_started(PLAYER)` → `advance_phase()`。
- `start_enemy_turn()`：`current_side = ENEMY` → `emit turn_started(ENEMY)`（不推进阶段）。
- `advance_phase()`：仅 PLAYER 侧有效 → `emit phase_changed(current_phase)`；带"每阶段最短停 0.3s"的锁（锁期间 `complete_current_phase()` 记 `_pending_phase_advance`，解锁后补执行）。
- `complete_current_phase()` → `_perform_phase_advance()`：`next == -1` 时 `emit turn_ended(PLAYER)`。

#### 5.3.2 Pattern

`PatternTypes`：`enum Type { INVALID, SINGLE, PAIR, THREE_OF_A_KIND, STRAIGHT, FLUSH, FULL_HOUSE, FOUR_OF_A_KIND }`；
`to_text()`；`get_priority()`：四条 7 > 葫芦 6 > 同花 5 > 顺子 4 > 三条 3 > 对子 2 > 单张 1 > 0。

`PatternEngine`：
- `detect_all(cards) -> Array[int]`：**按优先级降序**返回全部满足的牌型：
  - 1 张 → `[SINGLE]`；2 张同点 → `[PAIR]`；3 张同点 → `[THREE_OF_A_KIND]`；4 张同点 → `[FOUR_OF_A_KIND]`；
  - 5 张 → 依次判 `葫芦 → 同花 → 顺子`（葫芦与同花不会共存；**同花顺 = [FLUSH, STRAIGHT]**，这是右键切换牌型的唯一场景）；
  - 其他张数 / 不满足任何条件 → 空数组。
- `detect(cards)`：`detect_all()[0]`，空则 `INVALID`。
- ⚠ **已知缺口**：5 张的「四条 + 单张」与「两对 + 单张」**都判为无效牌型**（`_is_full_house` 要求恰好 2 种点数且计数为 `[2,3]`；顺子/同花也不满足）；4 张的「两对」同理无效。
- 顺子支持 `A-2-3-4-5` 与 `10-J-Q-K-A`（A 可作 1 或 14）。

#### 5.3.3 Resolver

`EffectStack`（RefCounted）：`push(effect, context)` / `resolve_all()`（协程，`MAX_RESOLVE_DEPTH = 1000`）/ `is_empty()` / `clear()` / `depth()`。
LIFO；`SkillResolver` 通过"逆序压入"实现"配置顺序执行"。

`SkillResolver`（RefCounted）：
```gdscript
var effect_stack := EffectStack.new()

_skill_database = {                      # 非单张牌型 → 技能
  PAIR:            merlin_pair_heal.tres,
  THREE_OF_A_KIND: three_great_bash.tres,
  STRAIGHT:        merlin_straight_dmg.tres,
  FLUSH:           merlin_flush_shield.tres,
  FULL_HOUSE:      full_house_iron_assault.tres,
  FOUR_OF_A_KIND:  four_kind_ruin_fist.tres,
}
_single_skills = {                       # 单张 → 按花色
  SPADE: single_spade.tres, HEART: single_heart.tres,
  CLUB:  single_club.tres,  DIAMOND: single_diamond.tres,
}
```
`get_skill_for_pattern(pattern_type, cards)`（单张按 `cards[0].suit`；未命中返回临时 `unknown_skill`）；
`resolve_played_cards(cards, pattern_type, context) -> Array`（详见 §4.4）；
`find_skill_by_name(name_or_id)`（控制台指令用）；
`_resolve_targets(target_type)`：`self`/`player` → `[player_controller]`；`single_enemy` → `context.enemy_target`，否则**自动选场景中第一个活着的敌人**；`all_enemies` → `context.enemy_targets`。
> `_skill_database` / `_single_skills` 是**硬编码 preload**，不是扫描 `Data/Skills/`。

#### 5.3.4 Effects（`Core/Effects/`，1 基类 + 19 具体）

| 文件 | 关键 params | 行为摘要 |
|---|---|---|
| `effect_base.gd` | — | `params` / `setup(p)` / `execute(context)`；辅助 `_append_log` / `_get_source_label` / `_get_player_controller` / `_get_deck_manager` / `_get_events_bus` |
| `damage_effect.gd` | `amount`, `damage_type="physical"`, `ignore_block=false` | 先算修正：`corruption_penalty` → ×0.5；`character_stats.bonus_damage` 加算；`_calc_final_damage`：+ 施法者 `strength`、目标 `vulnerable` ×1.5、目标各状态 `flat_damage_reduction × stacks` 减伤 → `BattleAPI.deal_damage` |
| `dot_damage_effect.gd` | `amount`, `damage_type="poison"` | 合并伤害 = `amount × context.status_stacks`；走 `deal_damage_ignore_block`；不吃任何修正 |
| `player_damage_effect.gd` | `amount` | `await BattleAPI.player_take_damage_async()`（怪打玩家 → 三选一） |
| `heal_effect.gd` | `amount` | ×0.5（腐蚀惩罚）+ `bonus_heal` + ♥Q 在库 +1 → `BattleAPI.heal` |
| `block_effect.gd` / `strip_block_effect.gd` | `amount` | `BattleAPI.add_block` / `strip_block` |
| `draw_effect.gd` | `amount` | `BattleAPI.draw_cards` |
| `buff_draw_effect.gd` | `amount` | ⚠ 直接改 `player_controller.cards_per_turn`（旧路径，当前技能表未使用） |
| `apply_status_effect.gd` | `status_data: StatusData`, `stacks=1`, `self_target=false` | 从 context 读 `caster_side` / `decay_delay` / `status_source_id` → `StatusComponent.apply_status(...)` |
| `cleanse_effect.gd` | `target_scope`, `filter_mode`, `status_ids`, `amount` | 按 `dispellable` + 倾向/指定 id 驱散；只支持 self / 全体敌人 / 单体敌人 |
| `corruption_effect.gd` | `amount=1` | 随机把 N 张**手牌**（必须是 `CardInstance`）标 `corrupted = true` |
| `cycle_effect.gd` | `draw=2`, `discard=1` | 抽 N → `ChoiceService` 多选弃 M |
| `scry_effect.gd` | `amount=3`, `draw=0` | 看就绪堆顶 N 张，选择 `draw` 张入手，其余放回堆顶 |
| `discard_effect.gd` | `amount=1`, `source` | 自动弃手牌前 N 张（`PlayerLifeComponent` 用它做非交互受伤） |
| `discard_cards_effect.gd` | `context.cards` | 弃"指定的"手牌（受伤选"弃手牌"用） |
| `discard_from_draw_effect.gd` | `amount` | 就绪堆顶 N 张 → 弃牌堆（受伤选"弃就绪堆"用） |
| `destroy_from_discard_effect.gd` | `amount` | 弃牌堆随机 N 张 → 销毁区 |
| `destroy_selected_effect.gd` | `context.cards` | 弃牌堆中"指定的"牌 → 销毁区（受伤选"销毁弃牌堆"用） |
| `tarot_manipulation_effect.gd` | `manipulation_type` + 各参数 | **旧塔罗操控路径**（`TarotCard.on_reveal_manipulations` / `ExploreOption.on_select_manipulations`）。**新效果牌走 `TarotEffectExecutor`，不走它** |

#### 5.3.5 Status

`Status`（RefCounted，运行时）：`data: StatusData` / `current_stacks` / `caster_side`（-1 = 未设置） / `decay_delay` / **`source_id`**（如 `"hold:clubs_j"`）。

`StatusComponent`（Node）：`_statuses: Array[Status]` + 三个注册表（periodic/manual/reactive）；`signal statuses_changed`。

| API | 说明 |
|---|---|
| `setup(stack, player_ctrl, deck_mgr, side)` | 注入 |
| `apply_status(status_data, stacks=1, source=null, caster_side=-1, decay_delay=0, source_id="")` | 查 `_find_status_by_source(id, source_id)`：已存在则按 `stack_behavior`（STACK 叠层钳到 `max_stacks` / REFRESH 不变）+ 刷新 caster_side + `decay_delay = max(旧,新)`；新状态 → `create_instance` + 注册触发器 + 执行 `on_apply_effects` |
| `get_statuses()` / `get_status_stacks(id)` | **同名多来源求和** |
| `remove_status(status)` | 清注册表 + 执行 `on_remove_effects` + emit |
| `remove_by_source_prefix(prefix) -> int` | 按来源整体撤销（持有型刷新用） |
| `trigger_manual(trigger_id) -> bool` | 手动触发后消耗该状态 |
| `_on_turn_started(side)` | ① `_decay_caster_statuses(side)`（caster_side 匹配者 -1 层，`decay_delay` 优先消耗）② `if side == owner_side: _on_periodic_event("turn_start")` |
| `_on_phase_changed(phase)` | **跳过 TURN_START**（避免与 `turn_started` 重复触发中毒），其余映射为 `draw_phase/play_phase/discard_phase/turn_end` |
| `_on_periodic_event(event_name)` | 收集满足 `min_stacks` 的触发器；**DoT 合并路径**（`_all_effects_are_dot` → 压 1 个）vs 分层路径（压 `stacks` 个）；再统一 tick 衰减（`tick_decay`，归零移除）；最后 `await resolve_all()` |
| `_on_damage_dealt(...)` | **`damage_type != "physical"` 直接 return**（荆棘只响应攻击伤害）；反弹目标 = 伤害来源节点（`source == "enemy_N"` 才解析）；`context.source = "status:<id>"` 防自触发；按层数重复 |
| `_on_heal_applied` / `_on_cards_drawn` | REACTIVE 分发 |

#### 5.3.6 Components

| 组件 | 基类 | 关键 API |
|---|---|---|
| `LifeComponent` | Node | `max_hp`（@export）/ `current_hp`（setter 钳制并 emit `hp_changed`）/ `signal died(source)` / 子类必须重写 `take_damage` / `heal` / `is_dead` |
| `PlayerLifeComponent` | LifeComponent | `setup(hm, dm, stack)`；`take_damage` = **非交互兜底**（压 N 个 `DiscardEffect` 自动弃手牌）；`heal` = 弃牌堆底 → 就绪堆；`is_dead()` **恒 false** |
| `EnemyLifeComponent` | LifeComponent | `enemy_index`；`_ready` 里 `current_hp = max_hp`；`take_damage` 直扣 HP，≤0 → `_emit_death` + `Events.enemy_died.emit(enemy_index)` |
| `BlockComponent` | Node | `current_block`（setter emit `block_changed`）/ `add_block` / `strip_block` / `absorb_damage(damage) -> 剩余` / `clear_block` / `has_block` |
| `HandCardComponent` | Node | `setup(hm, dm, stack)`；`absorb_damage_async(source, amount)`（§4.6）；`_pick_cards(pool, count, title, ui_mode)`；无堆可承受 → `player_died` |

#### 5.3.7 Cards

- `CardData`（Resource）：`enum Suit {SPADE, HEART, CLUB, DIAMOND}`、`enum CardType {NORMAL, PASSIVE_HOLD, PASSIVE_TRIGGER, ACTIVE, BIG_JOKER, SMALL_JOKER}`；
  字段 `id / suit / rank(1..13) / cost / card_type / display_name / description / art / tags / special_skill_id / special`；
  辅助 `get_suit_symbol()`（♠♥♣♦）/ `get_rank_text()`（A、2..10、J、Q、K）/ `get_short_text()`（如 `♠K`）/ `is_normal/is_jqk/is_joker/is_face_card`。
- `CardInstance`（**继承 CardData**）：额外 `corrupted: bool`、`instance_id: String`；`static from_template(data)` 逐字段深拷贝（`special` 共享——只读安全）+ 生成 `"ci_<ticks>_<rand>"`。
  设计理由（源码注释）：继承而非包裹，让 `card is CardData` 在所有消费侧成立，同时隔离 `.tres` 共享引用。
- `CardSpecialData`（Resource）：`hold_sequence` / `trigger_sequence` + `trigger_timing(BEFORE_PATTERN|AFTER_PATTERN)` / `active_sequence` + `active_choice_title/active_label/normal_label`；`has_hold()/has_trigger()/has_active()`。
- `EffectSequence`（Resource）：`effects: Array[ConfiguredEffect]` + `create_effects()`。

#### 5.3.8 Character

`CharacterStats`（RefCounted，跨战斗持久）字段：
身份 `character_id/display_name`；进度 `stage_index/loop_count`；生命 `max_hp/current_hp`；
三堆 `draw_pile/discard_pile/destroyed_pile`；`skills: Array[Skill]`；
大小王 `big_joker/little_joker`（CardData 引用）+ `big_joker_used/little_joker_used`；
全局加成 `bonus_damage/bonus_heal`（♠J/♥J）；`base_cards_per_turn/base_max_hand_size` + `modifiers: Dictionary`；
`gold` / `relics: Array`；`flags: Array[String]`；`statistics: Dictionary`；
`pre_battle_statuses: Array[Dictionary]`（`[{status_id, stacks}]`）；`_pre_battle_destroyed_count`。

方法要点：`init_from_data(data)`（`merlin.tres` → 初始 52 张牌 + 技能 + 大小王引用）；
`export_save()` / `load_from_save(data)`（§4.7）；
`get_cards_per_turn()` = base + `modifiers["cards_per_turn"]`；`get_max_hand_size()` 同理；
`get_damage_multiplier()` / `get_heal_multiplier()` / `get_modifier/add_modifier/remove_modifier`；
`replace_skill/add_skill/remove_skill`；
`add_card_to_draw_pile` / `destroy_card` / `destroy_random_cards(n)`（优先就绪堆） / `rest_at_bonfire()`；
`take_damage_outside_combat` / `heal_outside_combat` / `increase_max_hp` / `is_dead`；
`add_gold/spend_gold` / `add_relic/has_relic` / `add_flag/has_flag/remove_flag`；
`add_pre_battle_status/clear_pre_battle_status/has_pre_battle_status`；
`add_stat/get_stat`；`sync_after_battle(deck_manager)`（三堆拉回 + 统计战斗中新增销毁数）。

#### 5.3.9 Choice（见 §4.8）

`choice_service.gd`（autoload，无 class_name）/ `choice_provider_base.gd`（`ChoiceProviderBase`）/
`providers/ui_choice_provider.gd`（`UIChoiceProvider`）/ `providers/auto_choice_provider.gd`（`AutoChoiceProvider`）。

#### 5.3.10 Run

`RunSeed`（RefCounted）：
- `roll() -> int`：`int(Time.get_unix_time_from_system()) ^ randi() ^ int(Time.get_ticks_usec())`（多熵源）
- `parse(text) -> int`：空串 → `0`（0 = 随机）；纯数字且 ≤ 18 位 → 该数字；其他（字母/超长）→ `absi(t.hash())`

`RunState`（RefCounted）：
```gdscript
enum RunPhase { IN_NODE, AWAITING_TAROT_REVEAL, STAGE_TRANSITION, COMPLETE }
```
字段：`run_config` / `run_phase` / `current_node_id` / `visited_node_ids` / `run_seed`(int) / `run_seed_text`(String) / `rng` / `tarot_state`。
`init(config)`：`run_seed = config.run_seed if != 0 else RunSeed.roll()`；有 `stages` 则建 `TarotState` + `start_stage(stages[0])` → `AWAITING_TAROT_REVEAL`；否则走 v1 扁平 `nodes`。
`advance_to(id)`（`$` 前缀 → 塔罗指令）；`export_save()/load_from_save()`；`get_current_node()/has_current_node()`；`is_complete()/is_awaiting_tarot_reveal()/is_in_node()`；`has_visited(id)`。

`SkillLibrary`（`Core/Skills/skill_registry.gd`）：`SKILLS` 数组（14 行 `preload("res://Data/Skills/*.tres")`）+ `static get_skill_by_id(id)`。

#### 5.3.11 Combat（Demo 1.4）

`MonsterDeck`（RefCounted）：`draw_pile` / `discard_pile`；`_init()` → `build_full_deck()`（`DeckFactory.build_full_poker_deck()` = A~K × 4 花色 = **52 张**，shuffle）；
`draw(count) -> Array`（不足则 `_reshuffle_discard()`；仍不足则中断）；`discard(cards)`；`get_draw_count()` / `get_discard_count()`。

`EnemyTurnPlanner`（RefCounted）：`plan(hand, skills) -> Array[{skill, cards}]`：
skills 按 `priority` **降序**排序 → 循环（`guard < 64`）逐技能 `try_form(pattern, remaining)`，第一个成功的采用并消耗对应牌，直到无可凑 → 返回。
`try_form(pattern, cards)`：`SINGLE`（取首张）/ `PAIR|THREE_OF_A_KIND|FOUR_OF_A_KIND`（同点数 n 张）/ `STRAIGHT`（5 连，A 可 1 或 14）/ `FLUSH`（同花 5 张）/ `FULL_HOUSE`（3+2）。

#### 5.3.12 Tarot

`TarotState`（RefCounted，`RunState` 持有）字段：
`current_stage_index`；牌堆 `deck_pending`（待翻，**pop_back 弹顶**）/ `deck_consuming`（已翻未消化）/ `deck_revealed`（已消化历史）/ `discarded_in_stage`（被操控丢弃）；
抽牌视图状态 `candidate_pool`（上次未选中的，≤2）/ `path_slots`（已选路径）/ `current_choices` / `has_drawn_once`；
`current_card_id`；`special_tarot_pool`（周目级特殊牌池的运行时副本，移除式）；`stage_rng`。

| API | 说明 |
|---|---|
| `start_stage(deck, run_seed, special_pool)` | 清空全部运行时数组；`stage_rng.seed = run_seed + current_stage_index * 104729`（每关洗牌不同）；`_shuffle_with_constraints()` |
| `_shuffle_with_constraints(deck, rng)` | 找 `is_stage_start`（固定首位）/`is_stage_end`（固定末位），其余进 middle_pool；**Fisher-Yates + 拒绝采样 100 次**校验 `order_constraints`；失败则退化用原顺序；组装为 `[end, middle倒序, start]`（数组末尾 = 牌堆顶） |
| `draw_choices(is_first_draw)` | 首抽：从 `deck_pending` 弹最多 3 张；后续：`candidate_pool` 全部 + 补 1 张新牌 |
| `select_card(card_id, add_to_path=true)` | 未选中者进 `candidate_pool`，清空 `current_choices`，可选地把 `card_id` 追加到 `path_slots` |
| `get_priority_choice(deck)` | 返回 `current_choices` 中第一个 `is_stage_start or is_story` 的 card_id（**重要剧情牌锁定**） |
| `is_stage_complete()` | `deck_pending` 空 且 `deck_consuming` 空 且 候选/当前选项都空 |
| `take_special_card(id)` / `take_special_card_by_tag(tag)` / `has_special_card(id)` | 特殊牌池（移除式） |
| `export_save()` / `load_from_save(data, run_config)` | 只存 id 序列；`special_tarot_pool` 用 `RunConfig` 反查重建 |

`TarotEffectExecutor`（RefCounted）：`execute(effect: TarotEffectConfig, context) -> {ok, needs_ui, ui_data, message}`（**同步**；需要二次 UI 的原语只返回标记）。
context 需含 `tarot_state` / `run_config` / `character_stats` / `source_card_id`。

12 个原语（`const P_*`）：

| 原语 | params | 行为 |
|---|---|---|
| `insert_card` | `card_id`, `position: top/bottom/random` | 从 `stage.hidden_cards` 或 `special_tarot_pool` 取牌插入 `deck_pending`（取走后从池移除） |
| `remove_cards` | `tag? / card_id? / count?` | 从牌堆删除（**保护 `is_stage_start`/`is_stage_end`/`is_story`**）→ `discarded_in_stage` |
| `delay_cards` | `count`, `card_ids?` | 默认对当前选项：从各处移除后重插到"倒数 count 位" |
| `skip_cards` | `count` | 从**牌堆顶**丢 N 张非剧情牌，剧情牌保留；返回值附带 `skipped` 供视图播"抽三张丢弃"动画（**战车牌**） |
| `heal` | `amount` | `character_stats` 弃牌堆底 → 就绪堆并洗牌 |
| `wheel_of_fortune` | — | 预处理：弹出后续最多 3 张 → `needs_ui = "wheel_of_fortune"`；状态机走 `ChoiceService` 三选一后调 `apply_wheel_choice()`（选中回堆顶，其余 `discarded_in_stage`）（**命运之轮**） |
| `random_encounter` | `pool_tag?`, `count=1` | 按 tag 从特殊池、或随机从 `hidden_cards` 取牌插入堆顶 |
| `gain_gold` / `lose_gold` | `amount` | `character_stats.add_gold/spend_gold` + `Events.gold_changed` |
| `add_flag` | `flag` | `character_stats.add_flag` |
| `copy_cards` | `card_ids_to_copy`, `position` | 把指定牌**再插一份**进牌堆（**倒吊人**） |
| `reshuffle_revealed` | `count=3` | 从"走过的路径"（`path_slots` 去掉最后一张 + `deck_revealed`）挑 N 张非剧情牌，随机插回 `deck_pending`（**审判**） |

**塔罗数据结构**：
- `TarotCard`（Resource）：`card_id` / `card_type (NODE|EFFECT)` / `tarot_effect: TarotEffectConfig` / `display_name` / `major_arcana_index` / `description` / `art_texture` / `back_texture` / `entry_node_id` / `is_stage_start` / `is_stage_end` / `is_story` / `tags` / `on_reveal_effect: StatEffect` / `on_reveal_manipulations: Array[ConfiguredEffect]` / `node_pool: Array[ExploreNodeBase]`；
  `get_node_by_id` / `has_tag/has_any_tag` / `is_node_card()` / `is_effect_card()` / `is_config_valid()`。
- `TarotDeck`（Resource）：`deck_id` / `display_name` / `description` / `cards: Array[TarotCard]` / `hidden_cards` / `order_constraints: Array[Dictionary]`（`{before, after}`）/ `stage_complete_effect: StatEffect`；
  `get_card_by_id` / `get_hidden_card_by_id` / `remove_hidden_card` / `validate() -> PackedStringArray`（校验唯一 start/end、约束引用存在）。
- `TarotEffectConfig`（Resource）：`effect_type: String`（= 原语名）/ `params: Dictionary` / `adds_to_path: bool = true` / `description`；`is_valid()` / `get_param(k, default)`。

### 5.4 Deck

| 类 | 关键 API |
|---|---|
| `DeckFactory`（RefCounted，全 static） | `get_card_by_id(id) -> CardData`：`"{suit}_{rank}"`（rank 1..10）→ 现造基础牌；否则查 `SPECIAL_CARDS`（12 张 JQK）；再查 `JOKER_CARDS`。`build_starting_deck()`（40 基础 + 12 特殊）；`build_base_deck()`（只 40）；`build_full_poker_deck()`（A~K × 4 = 52，**怪物牌堆用**）；`build_character_deck(char_data)`（= 40 + 12，**不含大小王**）；`_make_base_card(suit, rank)` |
| `DeckManager`（Node） | 三堆 `draw_pile/discard_pile/destroyed_pile`；`init_deck(deck, discard=[], destroyed=[])`（复制 + 洗牌 + `_update_deck_count`）；`draw_card()`（**空 → emit `draw_failed`**，否则 `pop_front` + emit `card_drawn`）；`discard_card(card, reason)`（emit `card_discarded`）；`shuffle_draw_pile()`；`destroy_card(card)`（→ 销毁区 + **emit `card_destroyed`**）；`destroy_cards_from_discard(count)`（`pop_back` 逐个 + emit `card_destroyed`）；`get_hand_manager()`（经 `Battle/PlayerController` 反查）；`_update_deck_count()`（emit `deck_count_changed` / `destroy_count_changed`） |
| `HandManager`（Node） | `cards`；`setup(dm)`；`add_card/remove_card`（都 emit `hand_changed`）；`discard_all()`（emit `player_hand_discarded`）；`get_card_count/get_cards`；`sort_hand()`（rank 降序、同 rank 按 ♠♥♣♦）；`can_add_card()` 恒 true（上限逻辑在 `PlayerController`） |

### 5.5 CustomResources（数据模型总表）

| 类 | 关键 @export 字段 |
|---|---|
| `CardData` / `CardSpecialData` / `EffectSequence` | 见 §5.3.7 |
| `Skill` | `id / skill_name / description / pattern_type / target_type(NONE,SELF,PLAYER,SINGLE_ENEMY,ALL_ENEMIES) / rarity / effects: Array[ConfiguredEffect]`；`create_effects()` / `get_target_type_key()` |
| `StatusData` | `id / status_name / description / max_stacks / stack_behavior(REFRESH,STACK) / disposition(POSITIVE,NEGATIVE,NEUTRAL) / dispellable / triggers / flat_damage_reduction / tick_decay / decays_caster_turn / on_apply_effects / on_remove_effects`；`create_instance(stacks)` |
| `StatusTrigger` | `trigger_type(PERIODIC,REACTIVE,MANUAL) / event_name / signal_name / trigger_id / min_stacks / effects` |
| `ConfiguredEffect` | `effect_script_path: String` / `params: Dictionary`；`get_param()` |
| `EnemyData` | `id / enemy_name / max_hp / might(1..10) / skills: Array / description / time_bar_start(-1=无) / time_bar_tick=1 / time_bar_skill_id / has_phase_two / phase_two_hp_ratio=0.5 / phase_two_time_bar_growth` |
| `EnemySkill` | **extends Skill** + `priority: int`（越大越先尝试）；`pattern_type = INVALID` 表示"触发型"（不依赖牌型） |
| `BattleConfig` | `battle_id / battle_type(NORMAL,ELITE,BOSS,EVENT) / display_name / description / enemies: Array[EnemyData] / action_order: Array[int]（空=顺序）/ layout_mode(AUTO,CUSTOM) / custom_positions / background_texture / can_flee / special_rules / gold_reward_min|max / drops_relic / card_reward_pool / required_flags / victory_flags / pre_battle_dialogue_id / post_battle_dialogue_id`；`get_enemy_count()` / `get_enemy_position(i)`（AUTO = 中央 + 四角五点位）/ `get_action_order()` / `get_gold_reward()` / `has_special_rule()` |
| `CharacterData` | `id / display_name / base_hp=60 / big_joker / little_joker / base_deck / skill_slots: Array[CharacterSkillSlot] / base_cards_per_turn=5 / base_max_hand_size=8 / initial_hand_size=5 / discard_retain / base_gold`；`get_skill_slot_map()` |
| `CharacterStats` | 运行时（非 `.tres`），见 §5.3.8 |
| `RunConfig` | `run_id / display_name / character_data / start_node_id / nodes(DEPRECATED) / stages: Array[TarotDeck] / start_stage_id / special_tarot_pool / starting_gold / max_deck_size=108 / run_seed / run_seed_text`；`get_node_by_id()`（先 stages 的 `card.node_pool`，再 v1 `nodes`）/ `get_stage_by_id` / `get_start_stage` / `find_tarot_card_anywhere` / `get_node_count` |
| `CampaignData` | `campaign_id / display_name / description / stages: Array[Dictionary]{stage_id, display_name, deck_path, description} / start_stage_id / character_data / starting_gold / max_deck_size`；`get_stage_count/get_stage_config/get_start_stage_config/get_stage_index` |
| `TarotCard` / `TarotDeck` / `TarotEffectConfig` | 见 §5.3.12 |
| `ExploreNodeBase` | `id / display_name / description / next_node_id / required_flags / background / on_enter_effect / on_exit_effect / completion_flags`；`can_enter(stats)` / `has_enter_effect` / `has_exit_effect` |
| `NarrativeNode` | +`narrative_text / speaker / illustration` |
| `ChoiceNode` | +`event_text / illustration / options: Array[ExploreOption]` |
| `BattleNode` | +`battle_config: BattleConfig / victory_next_node / defeat_next_node / rewards_gold / rewards_cards / rewards_random_card_pool` |
| `ShopNode` | +`shop_data: ShopData` |
| `SettlementNode` | +`stats_to_show / settlement_title / settlement_subtitle / unlock_hint` |
| `DiceCheckNode` / `CardCheckNode` | **预留未实现**（骰子/抽卡判定：难度、面数、success/fail 跳转、成败效果） |
| `ExploreOption` | `label / description / condition: ConditionData / hides_if_unmet / effect: StatEffect / sets_flags / on_select_manipulations: Array[ConfiguredEffect] / next_node_id` |
| `ConditionData` | `target / comparison(HAS_FLAG,NOT_HAS_FLAG,GOLD_GTE/LTE,HP_GTE/LTE,MODIFIER_GTE/LTE) / expected_value`；`is_met(stats)` |
| `StatEffect` | `gold_change / heal_amount / damage_amount / add_cards / discard_from_draw / destroy_random_cards / set_flags / add_modifiers / add_pre_battle_statuses`；`apply(stats)`（直接改 `CharacterStats`，**不走战斗 EffectStack**）/ `is_empty()` |
| `ShopData` | `card_pool / card_prices / card_sale_index / card_sale_ratio / delete_cost / max_deletes / delete_cost_growth / relic_pool / relic_prices`；`get_card_price(i)` / `get_delete_cost(used)` / `can_delete(used)` |

### 5.6 Scenes/UI（战斗与全局 UI）

| 脚本 | 基类 | 职责 / 关键点 |
|---|---|---|
| `main_menu.gd` | Control | 背景 + 新游戏/加载；剧本面板含 `SeedRow/SeedInput` + `RandomSeedButton`（填 `RunManager.roll_seed()`）；`CAMPAIGNS` 硬编码 1 个剧本 |
| `hand_ui.gd` | HBoxContainer | 手牌渲染 + 选牌 + **多牌型候选切换** + 交互式选牌（`select_cards_async`）；`S` 键理牌；`_discard_limit` 限制弃牌阶段选牌数；**牌型候选集合变化时才重置 `_candidate_index`**（右键切换时保留） |
| `skill_token_ui.gd` | Control | 技能施放入口；左键点击/拖拽选敌；**右键**：主动型单张 → `skill_toggle_requested`；候选 ≥ 2 → `pattern_toggle_requested`；`_build_target_context()` 组装（含 `pattern_type` / `use_special` / `enemy_target(s)`） |
| `skill_token_state_machine.gd` + `skill_token_state.gd` / `_idle_state` / `_targeting_state` | Node | 施放交互状态机（直接施放 vs 拖拽选敌） |
| `player_hud.gd` | CanvasLayer | 玩家 HUD 容器（`get_hand_ui()` / `setup_jokers()`）；"结束回合"/"确认选择"按钮 |
| `status_bar_ui.gd` + `status_bar_entry.gd` | GridContainer / **Resource** | 状态图标行（监听 `statuses_changed`）；`status_bar_entry` 是条目数据 Resource |
| `enemy_card_bar.gd` | Node2D | ★ 威势格 + 出招可视化 + **行动计划标签**（`show_plan()`，Demo 1.5 新增）；`begin_turn/add_card/highlight_pattern/show_skill_name/consume_pattern/end_turn/hide_bar` |
| `enemy_ui.gd` / `enemy_hud.gd` | Node2D / CanvasLayer | 敌人形象（`set_enemy_index` / `set_targeted` / `contains_global_point`）；敌人 HUD 容器 |
| `intent_ui.gd` | PanelContainer | 敌人意图（显示 `might`） |
| `choice_overlay.gd` | CanvasLayer | `ChoiceService` 的弹窗列表实现（`present(request)`） |
| `pile_ui.gd` | Control | 抽牌堆/弃牌堆计数显示 |
| `joker_panel.gd` | Control | 左下角大小王图标 |
| `pattern_hint_ui.gd` / `skill_hint_ui.gd` | Label | 牌型/技能文字提示 |
| `battle_log_ui.gd` | Control | 右下角战斗日志 |
| `log_panel.gd` / `help_panel.gd` / `situation_panel.gd` | CanvasLayer | F2 日志（Tab 切简略/详细，可选中复制）/ F3 帮助 / F5 情况（含 `exclusive_skills` 展示） |
| `system_hud.gd` | CanvasLayer | 右上角 菜单(F1)/日志/帮助/情况/设置；F1 面板：重新载入 / 回主菜单 / 退出 + **种子显示与复制** + 自动存档信息（`%InfoLabel`） |
| `card_ui.gd` (.tscn) | Control | 单张手牌（`card_data` / `selected` / `corrupted` / `clicked` 信号） |
| `Scenes/Battle/victory_screen.gd` | CanvasLayer | `show_result(is_win, stats, text)`；"继续" → `RunManager.on_battle_resolved(text)` |
| `Scenes/Battle/time_bar_ui.gd` / `global_time_bar_ui.gd` | ProgressBar / CanvasLayer | 单体/全局时间条 |

战斗场景树（`Battle/battle.tscn`）：`Battle(BattleController, Node2D)` → `BattlefieldLayer`（`Background` / `PlayerCharacter` / `EffectsContainer` / `EnemyContainer`）+ `GlobalTimeBarUI` + `PlayerHUD` + `EnemyHUD` + `SystemHUD` + `Log` + `TurnManager` + `PlayerController`。

### 5.7 Scenes/Exploration（探索 + 塔罗抽牌视图）

`exploration_manager.gd`（`exploration.tscn` 根，Node2D）：`enum State { IDLE, IN_NARRATIVE, IN_CHOICE, IN_BATTLE, IN_SHOP, COMPLETE, AWAITING_TAROT_REVEAL }`；
连接 `narrative_continue_requested` / `event_choice_selected` / `shop_closed` / `run_completed` / `tarot_node_selected`；
`_ready` 判断"从战斗返回"或"按 run_phase 分派"；`_enter_current_node()` 自动存档 + 分发节点；`_advance_to(id)` 执行离开效果并推进。

场景树（`exploration.tscn`）：`ExplorationManager(Node2D)` → `BackgroundLayer/Background` + `NarrativePanel` + `ChoicePanel` + `ShopPanel` + `SettlementPanel` + `SystemHUD` + **`TarotDrawLayer`**。

面板脚本：`narrative_panel.gd` / `choice_panel.gd`（`show_choices(node)`，条件不满足可隐藏或禁用）/ `shop_panel.gd`（`show_shop(node)` 买牌/删卡/离开）/ `settlement_panel.gd`（`show_settlement(node)`）。

**塔罗抽牌视图**（`Scenes/Exploration/TarotDraw/`）：

| 文件 | 职责 |
|---|---|
| `tarot_draw_view.tscn` | 极简场景（挂 `tarot_draw_controller.gd`），UI **全部由代码构建** |
| `tarot_draw_controller.gd`（CanvasLayer，layer = 20） | 构建 UI（背景遮罩 / VFX 层 / 标题"命运之路" / **路径主区域**（60,300，1240×480）/ **右侧候选**（1360,336，460×280）/ 提示 / 右下抽牌堆 `back.png` + 计数）；持有状态机与 `TarotEffectExecutor`；`begin_draw()`（首抽全飞 / 后续只飞新补的 1 张）、`refresh_candidate_view()`、`apply_selection_to_path()`、`resolve_effect()`（含 `_animate_skip` 丢弃动画）、`run_wheel_selection()`、`emit_node_selected()`；`autostart_draw` 供测试关闭自动抽牌 |
| `tarot_draw_state_machine.gd` | `STATE_IDLE / DRAWING / SELECTING / EFFECT_SELECTING / RESOLVING`；`setup(ctrl)` → `register_state()` → `start()` |
| `tarot_draw_state.gd` + 5 个状态 | Idle（0.4s 自动抽牌，用 `_generation` 防旧协程误触发）→ Drawing（`await begin_draw()`）→ Selecting（刷新候选；有剧情牌则锁定其余）→ Resolving（NODE 牌 → 广播节点；EFFECT 牌 → 执行；wheel → EFFECT_SELECTING） |
| `tarot_path_view.gd` | 线性路径时间轴（150×300 竖牌，横向滚动到最新，滚轮浏览） |
| `tarot_candidate_view.gd` | ≤3 张候选（132×264）；剧情牌高亮（`Color(1.25,1.15,0.75)`）其余禁用变暗；`get_slot_global_center(i)` 供飞入动画定位 |

---

## 6. 数据资源清单（`Data/`）

| 目录 | 文件数 | 内容 |
|---|---|---|
| `Data/`（根） | 1 | `merlin.tres`（`CharacterData`：梅林，HP 60 / 抽 5 / 手牌上限 8 / `exclusive_skills` = pair_heal、straight_dmg、flush_shield / 大小王） |
| `Data/Battles/` | 4 | `villager_battle` / `villager_deepone_battle` / `elite_priest_battle` / `boss_tentacle` |
| `Data/Campaigns/` | 1 | `gate_of_boundary.tres`（界之门剧本） |
| `Data/Cards/` | 14 | 12 张 JQK（`{spades,hearts,clubs,diamonds}_{j,q,k}.tres`）+ `joker_big` + `joker_small` |
| `Data/Enemies/` | 4 | `villager` / `deep_one` / `fanatic_priest` / `boss_tentacle` |
| `Data/EnemySkills/` | 17 | boss ×7（corrupt_burst / double_strike / madness / mind_blast / ruin_grip / tendril_lash / thousand_whispers）、deep_one ×3（corrupt_touch / gaze / whisper）、priest ×5（blessing / blood_sacrifice / pray / time_blast / time_storm）、villager ×2（bite / frenzy） |
| `Data/Skills/` | 14 | 单张 ×5（`single_slash` + 四花色）、对子 ×2（`pair_double_strike` / `merlin_pair_heal`）、三条 ×1、顺子 ×2（`merlin_straight_dmg` / `straight_storm_blade`）、同花 ×2（`flush_element_burst` / `merlin_flush_shield`）、葫芦 ×1、四条 ×1 |
| `Data/Statuses/` | 11 | `thorns` / `poison` / `berserk` / `avalon_protection` / `pressure` / `suppress` / `fraying` / `strength` / `vigor` / `vulnerable` / `divine_shield` |
| `Data/Tarot/stage1_abyss_whispers/` | 1 + 24 + 21 | `deck.tres`（`TarotDeck`）+ `cards/*.tres`（24 张大阿尔卡那）+ `nodes/*.tres`（21 个节点：prologue / boss / settlement / death_elite / death_1_battle / devil_miniboss / emperor_buff / empress_reward / fool_event / hermit_shop / hierophant_blessing / justice_event / lovers_event / moon_mist / priestess_event / priestess_1_event / star_puzzle / strength_buff / sun_jackpot / temperance_rest / tower_rest） |

**状态效果语义速查**（与 `Docs/状态效果参数总表.md` 互补）：

| id | 机制 | 关键字段 |
|---|---|---|
| `poison` | PERIODIC `turn_start` → `DotDamageEffect` | `amount=1`、`damage_type="poison"`、`tick_decay=1`、`max_stacks=10` |
| `thorns` | REACTIVE `damage_dealt` 反弹来源 | 只响应 `physical`；`decays_caster_turn=true` |
| `vulnerable` | 受伤 ×1.5（在 `DamageEffect._calc_final_damage` 内） | `decays_caster_turn=true`、`max_stacks=99`、STACK |
| `strength` | 伤害 +stacks（施法者侧） | 永久（不衰减、无 PERIODIC） |
| `vigor` | 每层多抽 1 张（DRAW 阶段） | `decays_caster_turn=true` |
| `fraying` | 每层少抽 1 张，抽牌后移除 | `decays_caster_turn=true` |
| `suppress` | 无法打出非单张牌型 | `decays_caster_turn=true` |
| `pressure` | 手牌上限 -stacks | `decays_caster_turn=true` |
| `divine_shield` | 完全免疫一次伤害（BattleAPI 消耗 1 层） | `decays_caster_turn=true` |
| `avalon_protection` | `flat_damage_reduction=1`（每层 -1 伤害） | 永久 |
| `berserk` | PERIODIC `turn_start`，不衰减 | 永久 |

**卡牌"在库即生效"的隐性规则**（写在代码里，不在 `.tres` 中，改动前务必知道）：

| 牌 | 效果 | 实现位置 |
|---|---|---|
| ♠J (`spades_j`) | `bonus_damage += 1`（所有伤害 +1） | `BattleController.refresh_hold_effects` → `DamageEffect` |
| ♥J (`hearts_j`) | `bonus_heal += 1` | 同上 → `HealEffect` |
| ♦J (`diamonds_j`) | 弃牌阶段手牌上限 +1 | `PlayerController._on_phase_changed` / `_on_discard_cards_requested` |
| ♣J (`clubs_j`) | 持有型 → 施加 `thorns`（来源标记 `hold:clubs_j`） | `refresh_hold_effects`（靠 `special.hold_sequence`） |
| ♥Q (`hearts_q`) | 治疗量 +1 | `HealEffect._has_hearts_q` |

> 生效范围是 **就绪 + 弃牌**（**销毁不算**）；牌被销毁会触发 `Events.card_destroyed` → 重算（Demo 1.5 修复项）。

### 6.4 开发文档（`开发文档/`）

- 设计正文：`塔罗牌驱动的探索推进-设计方案.md`（72 KB，最全）、`塔罗抽牌视图-设计方案.md`、`怪物牌型机制-设计方案.md`、`塔罗牌驱动的探索推进-设计方案-自评评审.md`、`效果.md`、`塔罗牌demo.txt`、`塔罗牌驱动的探索推进.txt`、`塔罗牌总体设计.xlsx`
- 历史快照：`Demo0.95_总结.pdf`、`Demo0.95_现状总结.pdf`、`Demo1.0.pdf`、`Demo1.2现状.md`、`Demo1.3总结.md`、`设计总结.pdf`、`060821.ppt`、`1.docx`
- **策划讲解 PPT**：`WvsC战斗逻辑-策划讲解.pptx`（30 页，已由用户重排为"数据页就地穿插"版，含逐页演讲者备注）+ `WvsC战斗逻辑-解说文稿.md`（从 PPTX 备注导出的演讲稿）
- `Docs/状态效果参数总表.md`：状态参数表（中文）

---

## 7. Demo 1.5 本次改动汇总（按时间线）

| # | 改动 | 主要文件 |
|---|---|---|
| 1 | **塔罗抽牌视图重构**：独立视图 + 三选一 + 候选池 + 线性路径 + 飞入/丢弃动画；`exploration.tscn` 用 `TarotDrawLayer` 替换旧 `TarotLayer`；删除旧 `tarot_layer/pile/revealed_strip/reveal_anim` 与 4 个孤儿 `.tres` | `Scenes/Exploration/TarotDraw/*`、`exploration.tscn`、`exploration_manager.gd` |
| 2 | **抽牌表现**：自动抽牌（无需点击）、右下牌堆 `Art/Tarot/back.png`、首抽 3 张全飞入 / 后续只补缺的 1 张 | `tarot_draw_controller.gd`、`tarot_idle_state.gd` |
| 3 | **塔罗 4 张操控牌 → 效果牌**（`card_type = EFFECT`）：战车 `skip_cards`、审判 `reshuffle_revealed`、倒吊人 `copy_cards`、命运之轮 `wheel_of_fortune`；`skip_cards` 改为"丢弃 N 张非剧情牌 + 返回 skipped 供视图播动画" | `tarot_effect_executor.gd`、`Data/Tarot/**/cards/*.tres`、`tarot_draw_controller.gd` |
| 4 | **怪物牌型机制**（威势 + 技能优先级 + 共享 52 张牌堆）：`EnemyData.might/skills`（移除 `base_damage` / `ai_*` / `corrosion_*`）、`MonsterDeck`、`EnemyTurnPlanner`、`PlayerDamageEffect`、17 个 `EnemySkill.tres`、4 个怪物改造 | `Core/Combat/*`、`Core/Effects/player_damage_effect.gd`、`CustomResources/enemy_data.gd`、`Data/Enemies/*`、`Data/EnemySkills/*` |
| 5 | **敌人出招可视化**：头顶威势格、抽牌填充、牌型前移高亮、技能名 | `Scenes/UI/enemy_card_bar.gd`、`Battle/enemy.tscn` |
| 6 | **随机种子系统**：`RunSeed`（roll/parse）、`RunConfig.run_seed/run_seed_text`、`RunState` 保存与恢复、主菜单种子输入 + 随机按钮、F1 面板显示/复制、`TarotState.start_stage` 加"关卡索引偏移" | `Core/Run/run_seed.gd`、`CustomResources/run_config.gd`、`Core/Run/run_state.gd`、`main_menu.gd`、`system_hud.gd`、`Core/Tarot/tarot_state.gd` |
| 7 | **代码审查修复**：时间条触发技能改为"标记后串行执行"（避免与敌方行动序列并发抢玩家的受伤选择）；`enemy_ui` 显示"威势"；敌人死亡隐藏牌条；清理 `ExplorationManager` 死信号与 `TarotState._shuffle` 死循环 | `enemy_controller.gd`、`enemy_ui.gd`、`exploration_manager.gd`、`tarot_state.gd` |
| 8 | **持有型(buff)牌销毁即失效**：新增 `Events.card_destroyed`；`DeckManager.destroy_card` / `destroy_cards_from_discard` 广播；`Status.source_id` + `StatusComponent.apply_status(..., source_id)` + `_find_status_by_source` + `remove_by_source_prefix` + `get_status_stacks` 求和；`ApplyStatusEffect` 透传 `status_source_id`；`BattleController.refresh_hold_effects()`（可重算）+ `_on_card_destroyed`（`call_deferred` 防重入） | `Global/events.gd`、`Deck/deck_manager.gd`、`Core/Status/status.gd`、`Core/Status/status_component.gd`、`Core/Effects/apply_status_effect.gd`、`Battle/battle_controller.gd` |
| 9 | **同花顺右键切换牌型**：`PatternEngine.detect_all()`（+ `detect()` 取首选，删除 `_detect_five_cards`）；新增 `Events.pattern_candidates_updated` / `pattern_toggle_requested`；`HandUI._pattern_candidates/_candidate_index/_current_pattern()`；`SkillTokenUI` 右键优先"主动型单张切换"、否则"候选切换"；`PlayerController.request_skill_cast` 采用 `target_context.pattern_type` | `Core/Pattern/pattern_engine.gd`、`Global/events.gd`、`Scenes/UI/hand_ui.gd`、`Scenes/UI/skill_token_ui.gd`、`Battle/player_controller.gd` |
| 10 | **★ 敌方抽牌+规划提前到玩家回合开始**：`EnemyController` 拆分为 `plan_turn()`（抽牌+规划+展示计划）/ `execute_action()`（只执行已存计划，不再抽牌）+ `_planning` 重入守卫 + `_discard_planned_hand()`；`BattleController._on_turn_started(PLAYER)` → `_plan_enemy_turns()`；`EnemyCardBar.show_plan()/hide_plan()` 新增"计划：A → B"标签 | `Battle/enemy_controller.gd`、`Battle/battle_controller.gd`、`Scenes/UI/enemy_card_bar.gd` |
| 11 | **测试**：新增 `test_status_source` / `test_hold_destroy` / `test_pattern_candidates` / **`test_enemy_plan_timing`**；战斗相关 13 个套件全绿 | `tests/test_enemy_plan_timing.gd(.tscn)` 等 |
| 12 | **PPT 同步**：P6 总览 / P9 主线 2.2 / P22 主线 2.6 / P23 数据 D.5 / P27 实战 的文字与**演讲者备注**改写为"抽牌在玩家回合开始展示、执行在玩家回合结束"；`WvsC战斗逻辑-解说文稿.md` 重新导出 | `开发文档/WvsC战斗逻辑-策划讲解.pptx`、`WvsC战斗逻辑-解说文稿.md` |

### 7.1 本次改动中踩到并修掉的 bug（供后来者参考）

| bug | 症状 | 根因 | 修法 |
|---|---|---|---|
| `plan_turn` 非重入安全 | 玩家回合开始若被触发两次 → 怪物**重复抽牌**、共享牌堆流失 | `_has_plan` 要等规划结束才置 true，期间并发调用不设防 | 加 `_planning` 守卫（规划中直接 return） |
| `skip_cards` 未保护剧情牌 | 战车会把关键剧情牌一起跳过 | 早期实现只按张数丢弃 | 改为跳过"非 `is_stage_start`/`is_stage_end`/`is_story`"的牌，并返回 `skipped` 反馈给视图 |
| 时间条技能并发抢受伤选择 | 玩家受伤弹窗与敌方行动序列同时进行 | 在 `turn_started` 回调里直接 `await` 执行技能 | 回调里只记 `_pending_time_bar_skill`，由 `execute_action()` 串行执行 |
| 中毒被结算两次 | 中毒每回合掉血=应掉的两倍 | `turn_started` 与 `phase_changed(TURN_START)` 都触发 PERIODIC | `_on_phase_changed` 显式跳过 `TURN_START` |
| DoT 触发荆棘链式反弹 | 中毒伤害反过来触发荆棘 → 无限链 | 荆棘未过滤伤害类型 | `_on_damage_dealt` 里 `damage_type != "physical"` 早退；嗜血护符同理 |
| 销毁 buff 牌仍生效 | 把 ♣J 销毁后荆棘依旧 | 持有效果只在战斗开始算一次 | `Events.card_destroyed` → `refresh_hold_effects()` 重算（`call_deferred` 防重入） |

---

## 8. 测试体系

### 8.1 运行方式

```powershell
# 单个（推荐，务必 --quit-after）
& $GD --headless --path 'D:\Creation\WvsC' --quit-after 3000 'res://tests/<name>.tscn'

# 批量（PowerShell）
$gd = 'D:\En\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe'
foreach ($t in @('test_enemy_plan_timing','test_hold_destroy','e2e_combat_loop')) {
  $r = & $gd --headless --path 'D:\Creation\WvsC' --quit-after 3000 "res://tests/$t.tscn" 2>&1 |
       Select-String -Pattern 'ALL PASS|FAIL:'
  "$t => $r"
}
```

断言约定：脚本输出 `  PASS <label>` / `  FAIL <label>`，末尾打印 `[<name>] ALL PASS` 或 `[<name>] FAIL: N cases`，并 `get_tree().quit(0/1)`。
两类写法：`extends Node`（`_ready` + `await`）与 `extends SceneTree`（纯逻辑用例）。

⚠ **测试必须避免触发玩家受伤选择**：headless 下 `UIChoiceProvider` 会等 UI 输入而挂起。要么不执行敌方出招，要么先安装 `AutoChoiceProvider`（`strategy = "first_enabled"`）。

### 8.2 清单（30 个脚本，24 个有配套 `.tscn`）

| 测试 | 覆盖 |
|---|---|
| `e2e_combat_loop` | Effect → EffectStack LIFO → BattleAPI → 信号 全链路 |
| `integration_damage_choice` | `HandCardComponent.absorb_damage_async` + `ChoiceService`（AutoProvider） |
| `integration_life` | 生命/护甲组件 |
| `integration_skill_resolve` | `Skill.create_effects()` → EffectStack → BattleAPI → 信号 |
| `integration_special_card` | JQK 三类钩子（持有型 / 被动型同栈 / 主动型） |
| `integration_status` | 状态衰减（`decays_caster_turn` / `caster_side` / `tick_decay` + PERIODIC） |
| `test_status_source` | ★ 同 id 不同 `source_id` 独立 + `get_status_stacks` 求和 + `remove_by_source_prefix` |
| `test_hold_destroy` | ★ 端到端：♣J→荆棘、♠J→bonus_damage；销毁后荆棘移除 / bonus 归零 |
| `test_pattern_engine` | 牌型识别（SceneTree 模式） |
| `test_pattern_candidates` | ★ `detect_all` 候选数量与降序（同花顺 → `[同花, 顺子]`）、`detect` 取首选、以及对子/三条/四条/单张/葫芦/纯顺子/纯同花，并确认**两对 = 无效** |
| `test_enemy_turn_planner` | 各牌型凑牌（含 A 高低位）+ 优先级 + 4 个怪物 `.tres` 可加载 |
| `test_monster_deck` | 52 张构建 / 抽牌 / 弃牌 / 抽空洗回 |
| `test_enemy_battle_smoke` | `battle.tscn` 可加载 + 敌人已注入共享牌堆与技能表 |
| `test_enemy_plan_timing` | ★ 玩家回合内完成抽牌+规划；威势格与计划文本已显示；`plan_turn` 幂等 |
| `test_effect_stack` / `test_effect_loading` / `test_load_tres` | LIFO 顺序与动态压栈 / 效果脚本加载 / `.tres` 批量加载 |
| `test_skill_resolver_chain` | SceneTree 模式下的技能结算链（手动注册 autoload） |
| `test_turn_manager` | 回合/阶段推进 |
| `test_run_seed` | ★ 默认随机种子两次不同；固定种子可复现 |
| `test_seed_ui_smoke` | 主菜单有种子输入；F1 面板有种子显示/复制 |
| `test_tarot_state` | 洗牌（首尾固定 + 顺序约束）/ 翻牌消化 / 关完成 / 操控效果 / 存取档往返 |
| `test_tarot_primitive` | `TarotEffectExecutor` 各原语 |
| `test_tarot_draw_flow` | 首抽 3 / 后续 1+2 / `select_card` / 剧情优先 / 存档保留抽牌状态 |
| `test_tarot_draw_view` | 视图可实例化 + 关键方法无错 |
| `test_tarot_draw_integration` | 视图 × `ExplorationManager`（点牌 → Resolving → `tarot_node_selected` → 进节点） |
| `test_e2e_tarot_flow` | `RunManager.reveal_next_tarot` + `advance_to` 完整通跑（不依赖 UI） |
| `test_e2e_multi_stage` | 两关 `$stage_end` 切关 + `current_stage_index` 推进 + 关末 `TarotState` 重置 |
| `test_save_load_tarot` | 存档 → 读档 → `tarot_state`/`run_phase` 完整恢复 + `save_version` 校验 |
| `test_save_load_recovery` | 中断存档 → 重启读档 → 继续翻牌到通关 |

---

## 9. 约定与坑（踩过的，务必注意）

### 9.1 命名与风格

| 类别 | 约定 | 示例 |
|---|---|---|
| 文件 | `snake_case` | `damage_effect.gd` / `enemy_card_bar.gd` |
| 类 | `PascalCase` + `class_name` | `class_name EnemyController extends Node` |
| 信号 | `snake_case` **过去式** | `card_played` / `turn_ended` / `damage_dealt` |
| Autoload | `PascalCase` 且**不写 class_name** | `Events` / `BattleAPI` / `RunManager` |
| 常量 | `SCREAMING_SNAKE_CASE` | `MAX_RESOLVE_DEPTH` / `HOLD_SOURCE_PREFIX` |
| 回调 | `_on_xxx` | `_on_turn_started()` |
| 私有 | `_` 前缀 | `_statuses` / `_monster_deck` |

### 9.2 必须知道的坑

1. **`DirAccess.open("res://...")` 在导出的 exe 中不可靠** → 所有"按目录加载资源"的地方都改用**硬编码 `preload`**：
   `DeckFactory.SPECIAL_CARDS`、`SkillLibrary.SKILLS`、`SkillResolver` 的技能表、`BattleController.STATUS_DATA_MAP`、`MainMenu.CAMPAIGNS`。
   **新增卡牌/技能/状态/剧本时，除了建 `.tres`，还要在对应数组里加一行 `preload`。**
2. **信号 connect 的参数 arity 必须完全匹配**（即使有默认值）：`damage_dealt` 的监听者必须声明 `damage_type: String` 参数。
3. **`Array[Skill]` 等强类型数组**：`CharacterStats._deserialize_skills()` 必须返回 `Array[Skill]`，否则报
   "Trying to assign an array of type 'Array' to a variable of type 'Array[Skill]'"。
4. **autoload 名字不能当 `class_name`**：`Events` / `BattleAPI` / `RunManager` / `SaveManager` / `Log` / `ChoiceService` 都无 class_name。
   脚本内引用它们时，若担心 class_name 注册顺序，可像 `BattleAPI._get_events()` 那样用 `Engine.get_main_loop().root.get_node("Events")`。
5. **`Engine.get_main_loop().root.get_node("Battle")`** 是 `SkillResolver` / `StatusComponent` / `DeckManager` 用来反查战斗场景的惯用手法（它们不是节点，拿不到 `get_tree()`）。
6. **不要在效果栈内同步递归结算**：销毁牌 → 重算持有效果，必须 `call_deferred`（`_hold_refresh_pending` 合并同帧多次）。
7. **不要用裸 `print` 写关键日志**：用 `Log.s(msg, category)`（进面板）或 `Log.d()`；对外可见的战斗事件用 `Events.append_battle_log(msg, category)`。
8. **测试挂起**：`--quit-after N`（帧数）是必需的保险；历史上曾因"注释被误合并进 `func` 签名行"导致整个 headless 进程卡死（`_start_enemy_turn_sequence` 的注释就曾被并到签名行，已修）。
9. **Windows 控制台中文乱码**：PowerShell 里 `Select-String` 的中文匹配会失效/乱码。要读中文内容请用 Read/Grep 工具，或在脚本里**写 UTF-8 文件再读**（生成 PPT 时就是这么做的）。
10. **不要就地修改 `.tres` 原型**：需要运行时状态就实例化（`CardInstance` / `Status`）。`CardInstance.from_template` 里 `special` 是**有意共享**的（只读）。
11. **`StatusComponent._on_phase_changed` 显式跳过 `TURN_START`**：否则中毒会在玩家回合开始被结算两次。
12. **`damage_type != "physical"` 时必须早退**：荆棘反弹 / 嗜血护符都靠这个过滤 DoT，否则中毒会引发链式反弹。
13. **玩家"HP"不是真 HP**：`PlayerLifeComponent.current_hp` 基本不用；死亡判定在 `HandCardComponent`（三个堆都装不下伤害时）。
14. **`EnemyController.execute_action()` 有兜底 `plan_turn()`**：正常情况下不该触发；若日志里出现空计划，说明 `_on_turn_started(PLAYER)` 没跑（检查信号连接顺序）。
15. **`normalize` 一击**：改 `enemy_card_bar.gd` 这类 `Node2D` UI 时注意它 `_ready` 里要 `_reposition()`（位置依赖 `EnemyUI/Sprite` 的贴图尺寸与缩放）；换敌人立绘后威势格高度会自动跟着变。

### 9.3 内容扩展的"最简路径"

| 想加… | 步骤 |
|---|---|
| 新卡牌 | `Data/Cards/` 建 `.tres`（`CardData`，可选配 `special: CardSpecialData`）→ **在 `DeckFactory.SPECIAL_CARDS` 加一行 preload**（否则导出 exe 后丢失） |
| 新技能 | `Data/Skills/` 建 `.tres`（`Skill`，配 `effects: Array[ConfiguredEffect]`）→ 要被牌型触发需改 `SkillResolver._skill_database`；要被存档用还需进 `SkillLibrary.SKILLS` |
| 新状态 | `Data/Statuses/` 建 `.tres`（`StatusData` + `triggers`）→ 若用于持久前置状态，还需进 `BattleController.STATUS_DATA_MAP` |
| 新效果脚本 | 继承 `BaseEffect` 实现 `execute(context)` → 在 `ConfiguredEffect.effect_script_path` 填 `res://Core/Effects/xxx.gd` |
| 新敌人 | `Data/Enemies/` 建 `.tres`（`EnemyData`：`might` + `skills`）+ 需要的 `Data/EnemySkills/*.tres`（`priority` + `pattern_type` + `effects`） |
| 新战斗 | `Data/Battles/` 建 `.tres`（`BattleConfig`：`enemies` + `action_order` + 奖励 + flags）→ 挂到某个 `BattleNode.tres` |
| 新塔罗牌 | `Data/Tarot/<stage>/cards/` 建 `.tres`（`TarotCard`：NODE 需 `entry_node_id` + `node_pool`；EFFECT 需 `tarot_effect`）→ 加进 `deck.tres` 的 `cards` |
| 新塔罗原语 | 在 `TarotEffectExecutor` 加 `const P_XXX` + `match` 分支 + `_do_xxx()`（返回 `_ok()/_fail()`，或带 `needs_ui`） |
| 新剧本 | `Data/Campaigns/` 建 `.tres` → **在 `MainMenu.CAMPAIGNS` 加一行 preload** |
| 新遗物 | 继承 `RelicBase` 覆写 `_on_setup()` 连信号 → ⚠ 目前**没有挂载流程**（需先补"按 `character_stats.relics` 实例化 + `setup(effect_stack)`"） |

---

## 10. 已知问题 / 待办（按优先级）

| 优先级 | 项 | 说明 |
|---|---|---|
| 中 | **5 张「四条+单」与「两对+单」、4 张「两对」判为无效牌型** | `PatternEngine.detect_all()` 未覆盖这些组合，玩家选了会提示"非法牌型"。若策划认可，需补 `_is_four_with_kicker` / `_is_two_pair` 并定义其技能映射 |
| 中 | **战斗奖励"选择界面"未实现** | `BattleNode.rewards_random_card_pool` 目前是"随机直接塞进牌堆"（`RunManager._grant_battle_rewards`），没有 STS 式三选一 |
| 中 | **怪物无"治疗自身 HP"效果** | 效果库里没有 heal-self（`HealEffect` 走的是"玩家弃牌堆→就绪堆"语义） |
| 中 | **遗物系统只有示例** | `BloodlustCharm` 无挂载点；`character_stats.relics` 只存 id |
| 低 | `CharacterData.exclusive_skills` 仅用于"情况"面板展示 | 技能替换（`replace_skill`）流程未接 |
| 低 | `Battle/ai/EnemyAIBase` + `SimpleWeightAI` 是死代码 | 可直接删除 |
| 低 | `SaveManager.restore_from_save()` 是死代码 | 内部 `_build_run_config()` 返回 null |
| 低 | `GameConfig` 未注册为 autoload、运行时不读 | 要么接入 `CharacterStats`，要么删 |
| 低 | `RunConfig.nodes`（v1 扁平节点）已 DEPRECATED | 仅作 fallback；可考虑移除 |
| 低 | `DiceCheckNode` / `CardCheckNode` 只有数据结构 | 无节点分发逻辑 |
| 低 | `BattleConfig.special_rules` / `drops_relic` / `card_reward_pool` 预留未接线 | — |
| 低 | 设置面板是占位（`SystemHUD._on_settings_button` 只打 log） | — |
| 低 | 音效/音乐未实现（`BaseEffect.sound` 预留） | — |
| 低 | 根目录 `game_err.txt` / `_e1.txt` 是无用残留 | 可删 |
| 低 | `Data/Tarot/**/cards/` 中 `card_death.tres` 与 `card_death_1.tres`、`card_priestess.tres` 与 `card_priestess_1.tres` 疑似重复编号 | 需策划确认是否冗余 |
| 低 | PPT 中"D 系列代号"顺序倒挂（D.6 出现在 D.4 之前），塔罗 2 页未补 | 用户已说 PPT 备注自行维护 |

**下一步最可能的方向**（供参考）：
1. 按策划确认补齐"四条+1 / 两对"牌型（影响 `PatternEngine` + `SkillResolver._skill_database` + 新 `.tres`）。
2. 实现战斗奖励三选一 UI（新 `ChoiceService` 调用点 + `BattleNode` 奖励改造）。
3. 补齐怪物自疗效果（新增 heal-self 效果）+ 更多 `EnemySkill`。
4. 接入遗物运行时（实例化 + `setup(effect_stack)` + `character_stats.relics` 装载）。
5. 追加塔罗关（新 `TarotDeck.tres` + `CampaignData.stages` 追加）。

---

## 11. 快速参考

### 11.1 常用命令

```powershell
$GD = 'D:\En\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe'

# 编译健康检查
& $GD --headless --path 'D:\Creation\WvsC' --quit

# 导入资源
& $GD --headless --path 'D:\Creation\WvsC' --import --quit

# 跑测试（示例）
& $GD --headless --path 'D:\Creation\WvsC' --quit-after 3000 'res://tests/e2e_combat_loop.tscn'

# 直接启动游戏
& $GD --path 'D:\Creation\WvsC'
```

存档：`C:\Users\dears\AppData\Roaming\Godot\app_userdata\WvsC\save.json`

### 11.2 grep 定位表

| 目标 | 模式 |
|---|---|
| 全部全局信号 | `^signal ` in `Global/events.gd` |
| 全部效果类 | `extends "res://Core/Effects/effect_base.gd"` |
| 战斗 API 调用点 | `BattleAPI\.` |
| 事件总线引用 | `Events\.` |
| 牌型→技能映射 | `_skill_database` in `Core/Resolver/skill_resolver.gd` |
| 塔罗原语 | `const P_` in `Core/Tarot/tarot_effect_executor.gd` |
| 回合阶段回调 | `func _on_turn_started` / `func _on_phase_changed` / `func _on_turn_ended` |
| 数据字段 | `@export` in `CustomResources/*.gd` |
| 怪物技能数值 | `Data/EnemySkills/*.tres`（`priority` / `pattern_type` / `params`） |
| 场景入口 | `--headless --path . res://Scenes/UI/main_menu.tscn`（主场景） |

### 11.3 关键常量速查

| 常量 | 值 | 位置 |
|---|---|---|
| `MAX_RESOLVE_DEPTH` | 1000 | `Core/Resolver/effect_stack.gd` |
| `HOLD_SOURCE_PREFIX` | `"hold:"` | `Battle/battle_controller.gd` |
| `SAVE_VERSION` | 2 | `Global/save_manager.gd` |
| `Log.MAX_ENTRIES` | 500 | `Global/log_manager.gd` |
| `TurnManager.min_phase_duration_seconds` | 0.3 | `Core/Turn/turn_manager.gd` |
| `EnemyController.action_delay_seconds` | 0.3（@export） | `Battle/enemy_controller.gd` |
| `EnemyTurnPlanner` 循环上限 | `guard < 64` | `Core/Combat/enemy_turn_planner.gd` |
| 塔罗每关种子偏移 | `104729` | `Core/Tarot/tarot_state.gd` |
| 塔罗洗牌拒绝采样次数 | 100 | 同上 |
| `TarotIdleState.AUTO_DRAW_DELAY` | 0.4 | `Scenes/Exploration/TarotDraw/tarot_idle_state.gd` |
| 怪物牌堆张数 | 52（A~K × 4） | `DeckFactory.build_full_poker_deck()` |
| 玩家初始牌堆 | 52（A~10 × 4 = 40 + JQK 12） | `DeckFactory.build_character_deck()` |
| 时间条推进规则 | 每 10 点伤害 → 3 格 | `BattleController._on_damage_dealt` |
| 基础牌 id 格式 | `"{suit}_{rank}"`（suit 0..3，rank 1..10） | `DeckFactory._BASE_ID_PATTERN` |
| 卡牌实例 id 格式 | `"ci_<ticks>_<rand>"` | `Core/Cards/card_instance.gd` |

---

## 12. 与本文档相关的其他文档

| 文档 | 关系 |
|---|---|
| `Docs/PROJECT_STATUS.md` | **旧版**（2026-07-22）。架构分层、autoload、存档机制、命名约定等仍然适用；但缺少塔罗/怪物牌型/种子/右键切换等内容 |
| `Docs/状态效果参数总表.md` | 状态数值总表（策划向） |
| `开发文档/塔罗牌驱动的探索推进-设计方案.md` | 塔罗系统最完整设计（`TarotState` / 洗牌约束 / 存档 §9.2 等） |
| `开发文档/塔罗抽牌视图-设计方案.md` | 抽牌视图与效果原语设计（§5 原语表） |
| `开发文档/怪物牌型机制-设计方案.md` | 威势 / 技能优先级 / 时间条设计 |
| `开发文档/WvsC战斗逻辑-策划讲解.pptx` + `WvsC战斗逻辑-解说文稿.md` | 面向策划的战斗逻辑讲解（已与本次改动同步） |
| `开发文档/Demo1.3总结.md` / `Demo1.2现状.md` | 更早的版本总结（可作为"为什么这么设计"的语境） |

---

## 13. CSV ↔ .tres 批量配置工具（Demo 1.6）

> 让策划**只填表格**即可批量生成 `.tres`，并能把文件夹里的 `.tres` 反导出为 CSV。

### 13.1 位置与入口

```
addons/csv_tres/                    编辑器插件（内置）
├── plugin.gd / plugin.cfg          底部面板「CSV ↔ TRES」：导出 / 导入 / 生成注册表 / Dry-run
└── core/
    ├── csv_io.gd                   CSV 读写（引号/逗号/换行转义、UTF-8 BOM）
    ├── value_codec.gd              单元格 ↔ 值（int/float/bool/String/数组/Vector2/枚举名）
    ├── csv_schema.gd               表定义（字段自动反射；引用与子表显式声明）+ 注册表规格
    ├── csv_exporter.gd             .tres 文件夹 → CSV（主表 + 任意层级子表）
    ├── csv_importer.gd             CSV → .tres（解析→校验→预览→写入，全写或全不写）
    └── registry_gen.gd             扫描目录 → 生成 {key: preload()} 注册表
tools/csv_cli.gd(.tscn)             命令行 / CI 入口
res://Design/Tables/                生成的 CSV（★ 目录内有 .gdignore，见 13.5）
res://Generated/*.gd                自动生成的注册表（勿手改）
```

命令行用法：
```powershell
$GD = 'D:\En\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe'
& $GD --headless --path . res://tools/csv_cli.tscn -- export all          # .tres → CSV
& $GD --headless --path . res://tools/csv_cli.tscn -- import all --dry    # 只校验+预览
& $GD --headless --path . res://tools/csv_cli.tscn -- import all          # CSV → .tres（并重生成注册表）
& $GD --headless --path . res://tools/csv_cli.tscn -- registry            # 仅重生成注册表
```

### 13.2 已支持的表（7 张 / 17 个 CSV）

| 表 | CSV | 目标 | 说明 |
|---|---|---|---|
| 怪物 | `enemies.csv` | `Data/Enemies/` | `skills` 引用列表 |
| 怪物技能 | `enemy_skills.csv` + `enemy_skill_effects.csv` | `Data/EnemySkills/` | 枚举名 + 效果子表 |
| 玩家技能 | `skills.csv` + `skill_effects.csv` | `Data/Skills/` | 技能不含角色/槽位绑定（见 13.4） |
| 状态 | `statuses.csv` + `status_triggers.csv` + **`status_trigger_effects.csv`** + `status_apply_effects.csv` + `status_remove_effects.csv` | `Data/Statuses/` | **三层嵌套**（状态→触发器→效果） |
| 战斗 | `battles.csv` | `Data/Battles/` | 枚举 + 引用列表 + `int[]`/`Vector2[]` + 纹理路径 |
| 卡牌 | `cards.csv` + `card_special.csv` + `card_special_effects.csv` | `Data/Cards/` | **四层嵌套**（卡→special→{hold/trigger/active}_sequence→效果），用 `slot` 列区分 |
| 剧本 | `campaigns.csv` + `campaign_stages.csv` | `Data/Campaigns/` | 关卡列表（`Array[Dictionary]`） |
| 角色 | `characters.csv` + `character_skills.csv` | `Data/`（`merlin.tres`） | 初始属性 + 技能槽位（槽位→技能） |

未表化：**商店**（`ShopData` 无 `id`，计划用算法随机生成）、**塔罗牌/探索节点**（节点是图结构）。

### 13.3 字段规则

- **列名 = `@export` 字段名**（自动反射；新增 `@export` 会自动多一列）。
- **枚举写名字**（如 `PAIR` / `Player` / `Stack`），工具与数字互转；填错会列出可选值。
- 多值用 `|` 分隔（`skills`、`tags`、`card_prices`…）；布尔写 `TRUE`/`FALSE`；空格子=默认值。
- 引用字段写**目标 id**（如 `deep_one`、`thorns`），工具按目录找 `.tres`。
- 纹理字段写 **res:// 路径**（如 `res://Art/Scene/hall.png`）。
- 效果子表：`effect` 列填**别名**（`damage`/`heal`/`apply_status`/`sequence`…，见 `CsvSchema.effect_alias_map()`），常用参数单列（`amount`/`stacks`/`damage_type`/`status`），冷门参数写 `extra_params`（JSON）。
- 用 Excel/WPS 编辑，保存为 **CSV UTF-8**。

### 13.4 注册表自动生成（替代手写 preload）

`CsvSchema.registry_specs()` 定义的目录会被扫描并生成 `res://Generated/*.gd`：
`enemy_registry` / `enemy_skill_registry` / `skill_registry` / `status_registry` / `card_registry` / `campaign_registry` / `tarot_hidden_registry`。

消费方 `preload("res://Generated/xxx.gd")` 后用 `.get_entry(id)` / `.all_entries()`。已接入：
- `SkillLibrary.SKILLS`、`DeckFactory.SPECIAL_CARDS/JOKER_CARDS`、`BattleController.STATUS_DATA_MAP`、`MainMenu.CAMPAIGNS`
- `SkillResolver` 的「牌型/花色 → 技能」表 ← 角色的 `skill_slots`（由 `character_skills.csv` 配置，槽位名 = `PatternTypes.Type`/`CardData.Suit` 的枚举名），不再有全局默认技能表

**新增卡牌/技能/状态/剧本/角色：只建 CSV 行（或 `.tres`）+ 重生成注册表，不再改代码。**

### 13.5 ⚠ 坑：`res://` 下的 `.csv` 会被 Godot 当成翻译源导入

会生成 `*.csv.import` 和 `*.translation` 垃圾。已在 `res://Design/.gdignore` 让 Godot 忽略该目录，**不要删除它**。

### 13.6 往返一致性

`tests/test_csv_roundtrip.tscn`：对每张表「导出真实数据 → 导入到 `res://Generated/_csvtest/` → 再导出 → 逐字节比对」。改 schema/编解码后务必跑它。

> 注：导入是「已存在的 `.tres` load 后改字段再存」（**保留 uid**），不会新建导致引用断链；CSV 里删掉的行会**同步删除**对应 `.tres`。

---

*（本文档由本次会话基于实际代码逐文件核对生成；若与代码冲突，以代码为准，并请顺手更新本文档。）*
