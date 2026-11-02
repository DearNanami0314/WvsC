# Demo 1.3 项目总结

> **生成日期**: 2026-08-18
> **Godot 版本**: 4.7 (GL Compatibility)
> **主场景**: `res://Scenes/UI/main_menu.tscn`
> **项目路径**: `D:\Creation\WvsC`

---

## 目录

- [一、项目整体情况](#一项目整体情况)
- [二、系统架构与类关系](#二系统架构与类关系)
- [三、系统协作流程](#三系统协作流程)
- [四、物理文件结构](#四物理文件结构)
- [五、数据配置指南](#五数据配置指南)
- [六、其他](#六其他)

---

## 一、项目整体情况

### 1.1 定位

**法师大战克苏鲁（WvsC）** 是一款以**卡牌对战为核心的肉鸽（Roguelike）策略游戏**。玩家在一个充满不稳定性的幻想世界中，利用手中的卡牌应对战斗与事件。

**关键词**: 卡牌、肉鸽、构筑

### 1.2 核心特色

- **牌型触发技能**: 扑克牌型（对子/三条/顺子/同花/葫芦/四条）触发对应技能
- **牌堆即生命**: 就绪牌堆=当前血量，弃牌堆=已消耗，销毁牌=永久损失
- **塔罗牌驱动探索**: 22 张大阿尔卡那牌作为关卡推进载体，每张牌绑定一个节点链
- **神秘世界观**: 法师穿梭到回响礼堂的神秘时空，克苏鲁风格

### 1.3 风格

- 画风：神秘、混乱、微弱秩序、偶尔恶搞
- 故事背景服务于玩法，使规则可解释
- 万事如牌的 UI 概念

### 1.4 设计原则摘要（来自设计总结.pdf）

| 要点 | 说明 |
|------|------|
| 初始牌库 | 40 张（四花色 A-10）+ JQK 特殊牌 + 双王奥义 |
| 牌库上限 | 108 张 |
| 牌型每回合限一次 | 非单张牌型每回合只能用一次 |
| 伤害结算 | 普通伤害=弃牌；精神伤害=牌被打了 DEBUFF |
| 治疗 | 从弃牌堆底部洗混回就绪牌堆 |
| 战败 | 就绪+弃牌均空时再受伤 / 就绪空时需抽牌 |
| 流程 | 剧本⊆关⊆幕，战斗:非战斗 ≈ 7:3 |
| 无传统地图 | 仅逻辑地图，探索路线由塔罗牌堆揭示 |

### 1.5 版本演进

| 版本 | 重点 |
|------|------|
| Demo 1.0 | 战斗系统 + 扁平节点序列探索 |
| Demo 1.1 | 引入塔罗牌驱动探索（v2），多关架构，存档 v2 |
| Demo 1.2 | 完整 22 张大阿尔卡那 + 2 张隐藏牌 + 剧本选择 + 数据化 |
| **Demo 1.3** | **当前版本**，文档整理与测试更新 |

---

## 二、系统架构与类关系

### 2.1 系统划分

项目按职责划分为 **9 个系统**：

| 系统 | 职责 | 核心脚本 |
|------|------|---------|
| **全局基础设施** | Autoload 单例、事件总线、存档、日志 | `Global/events.gd`, `run_manager.gd`, `save_manager.gd`, `log_manager.gd`, `battle_api.gd` |
| **战斗系统** | 回合管理、出牌、敌人AI、胜负判定 | `Battle/battle_controller.gd`, `player_controller.gd`, `enemy_controller.gd` |
| **探索系统** | 场景管理、节点分发、流程推进 | `Scenes/Exploration/exploration_manager.gd` |
| **塔罗牌系统** | 关卡牌堆、翻牌、操控效果 | `Core/Tarot/tarot_state.gd`, `Scenes/Exploration/tarot_*.gd` |
| **牌堆/抽卡系统** | 抽牌、弃牌、销毁、理牌 | `Deck/deck_manager.gd`, `hand_manager.gd`, `deck_factory.gd` |
| **技能/效果系统** | 牌型识别、技能结算、效果栈 | `Core/Pattern/pattern_engine.gd`, `Core/Resolver/skill_resolver.gd`, `effect_stack.gd` |
| **状态系统** | Buff/Debuff 施加、触发、衰减 | `Core/Status/status.gd`, `status_component.gd` |
| **数据资源系统** | 静态配置数据（.tres 文件） | `CustomResources/*.gd` |
| **UI 系统** | 用户界面、卡牌渲染、面板 | `Scenes/UI/*.gd` |

### 2.2 Autoload 单例（6 个）

| 单例 | 路径 | 职责 |
|------|------|------|
| `Events` | `Global/events.gd` | 全局事件总线（50+ 信号），所有跨模块通信通过它 |
| `BattleAPI` | `Global/battle_api.gd` | 战斗操作唯一入口（伤害/治疗/护甲/抽牌），效果不直接改世界状态 |
| `ChoiceService` | `Core/Choice/choice_service.gd` | 通用选择服务（展示选项→玩家选择），通过 provider 解耦 UI |
| `RunManager` | `Global/run_manager.gd` | 周目生命周期 + 场景切换中枢，持有 RunState + CharacterStats 跨场景持久 |
| `SaveManager` | `Global/save_manager.gd` | JSON 单槽存档，自动存档（进入节点/战斗前） |
| `Log` | `Global/log_manager.gd` | 双通道日志（`Log.s()` 简略 / `Log.d()` 详细），跨场景持久 LogPanel |

### 2.3 关键类继承关系

#### 探索节点继承树

```
ExploreNodeBase (Resource)
├── NarrativeNode        # 叙事/过场 (narrative_text, speaker)
├── ChoiceNode           # 事件抉择 (event_text, options: Array[ExploreOption])
├── BattleNode           # 战斗 (battle_config, victory/defeat_next, rewards)
├── ShopNode             # 商店 (shop_data: ShopData)
├── SettlementNode       # 结算 (stats_to_show, settlement_title)
├── DiceCheckNode        # 骰子判定 (预留未实现)
└── CardCheckNode        # 抽牌判定 (预留未实现)
```

#### 效果继承关系

```
BaseEffect (RefCounted)
├── DamageEffect         # 物理伤害（吃 Strength/Vulnerable/护甲）
├── DotDamageEffect      # DoT 伤害（无视护甲）
├── HealEffect           # 治疗（弃牌堆→就绪牌堆）
├── DrawEffect           # 抽牌
├── DiscardEffect        # 弃牌
├── BlockEffect          # 增护甲
├── StripBlockEffect     # 削护甲
├── ApplyStatusEffect    # 施加状态
├── CleanseEffect        # 净化
├── ScryEffect           # 检视牌堆顶
├── CorruptionEffect     # 腐蚀
├── CycleEffect          # 弃X抽X
└── TarotManipulationEffect  # 塔罗操控（8种类型）
```

#### Resource vs RefCounted 使用规则

| 类型 | 用途 | 代表类 |
|------|------|--------|
| **Resource** | 静态配置数据，.tres 文件存储 | `CardData`, `EnemyData`, `StatusData`, `TarotCard`, `TarotDeck`, `BattleConfig`, `RunConfig`, `CampaignData`, `ExploreNodeBase*`, `SkillData`, `CharacterData` |
| **RefCounted** | 运行时实例，可能含复杂逻辑 | `Status`, `RunState`, `TarotState`, `CharacterStats`, `EffectStack`, `BaseEffect*` |

#### 状态系统类关系

```
StatusData (Resource, 配置模板)
  └── triggers: Array[StatusTrigger]
        └── trigger_type: PERIODIC / REACTIVE / MANUAL
        └── effects: Array[ConfiguredEffect]

StatusData.create_instance() → Status (RefCounted, 运行时实例)
  └── 由 StatusComponent (Node) 管理生命周期
        ├── PERIODIC: 监听 turn_started / phase_changed
        ├── REACTIVE: 连接 damage_dealt / heal_applied / cards_drawn
        └── MANUAL: 外部调用 trigger_manual(id)
```

### 2.4 架构核心原则

1. **Events 总线解耦**: 模块间不直接引用，通过 Events 信号通信
2. **数据驱动**: Resource 存配置，RefCounted 存运行时状态
3. **BattleAPI 委托**: 效果不直接修改世界状态，统一通过 BattleAPI
4. **EffectStack LIFO**: 效果逆序压栈，协程化执行，支持连锁

---

## 三、系统协作流程

### 3.1 完整周目流程

```
┌──────────────────┐
│    主菜单         │
│ main_menu.tscn   │
└────────┬─────────┘
         │ [新游戏] → 剧本选择面板
         │ [加载游戏] → load_saved_run()
         ▼
┌───────────────────────────────────┐
│ _build_run_config_from_campaign() │
│  从 CampaignData .tres 加载       │
│  TarotDeck[] → RunConfig.stages   │
└───────────────────────────────────┘
         │
         ▼
┌──────────────────┐
│   探索场景        │  ←──────┐
│ exploration.tscn │         │
└────────┬─────────┘         │
         │                   │
         ▼                   │
┌────────────────────────────┐ │
│ 塔罗翻牌流程                │ │
│  玩家点击牌堆               │ │
│  → reveal_next_tarot()     │ │
│  → 应用 on_reveal_effect   │ │
│  → 应用 on_reveal_manips   │ │
│  → tarot_card_revealed     │ │
│  → 翻牌动画                │ │
│  → tarot_ready_to_enter    │ │
│  → 进入 entry_node_id      │ │
└────────────────────────────┘ │
         │                   │
         ▼                   │
┌────────────────────────────┐ │
│ 节点链执行                  │ │
│  _enter_current_node()     │ │
│  ├─ NarrativeNode → 叙事   │ │
│  ├─ ChoiceNode → 选择     │ │
│  ├─ BattleNode → 战斗 ────┼─┼──→ battle.tscn
│  ├─ ShopNode → 商店       │ │      │
│  └─ SettlementNode → 结算 │ │      │
│                            │ │      │
│  节点完成 → _advance_to()  │ │      │
│  ├─ next_node_id           │ │      │
│  └─ "$tarot_reveal"        │ │      │
│      → 回到翻牌流程 ───────┼─┘      │
│                             │       │
│  "$stage_end" → 下一关      │       │
│  "$run_end" → 周目完成      │       │
└─────────────────────────────┘       │
                                      │
┌──────────────────────────────┐      │
│     战斗场景                  │      │
│     battle.tscn              │◄─────┘
│  BattleController._ready()   │
│  ├─ 构建牌组（三堆恢复）      │
│  ├─ _apply_hold_effects()    │
│  ├─ _apply_pre_battle_statuses()│
│  └─ start_player_turn()      │
│                              │
│  [战斗循环]                  │
│  玩家回合5阶段 ↔ 敌人回合    │
│                              │
│  [战斗结束]                  │
│  → VictoryScreen             │
│  → on_battle_resolved()      │
│  → 场景切回 exploration ────→┘
└──────────────────────────────┘

[周目完成]
  → Events.run_completed
  → RunManager.end_run()
  → 删除存档
  → 返回主菜单
```

### 3.2 战斗循环

#### 战斗初始化

```
BattleController._ready()
├─ 加载 BattleConfig（敌人配置）
├─ 构建牌组（draw_pile + discard_pile + destroyed_pile 从 CharacterStats 恢复）
├─ 初始化玩家组件（Life/Block/Status/HandCard）
├─ 刷新敌人节点（从 battle_config.enemies 读取）
├─ _apply_hold_effects(battle_deck)     ← 持有型 JQK 效果
├─ _apply_pre_battle_statuses()         ← 持续性前置状态（如闪避祝福）
└─ turn_manager.start_player_turn()
```

#### 玩家回合 5 阶段

```
TURN_START → DRAW → PLAY → DISCARD → TURN_END → 敌方回合 → TURN_START
```

| 阶段 | 操作 |
|------|------|
| **TURN_START** | 状态衰减检测、回合开始重置 |
| **DRAW** | 抽 `cards_per_turn` 张（活力+vigor，虚损-fraying），腐蚀惩罚检查 |
| **PLAY** | 玩家选牌→识别牌型→查技能→结算效果；非单张每回合限一次；抑制状态阻止非单张 |
| **DISCARD** | 手牌超上限则弃牌（压力-pressure 减上限，♦J 加上限） |
| **TURN_END** | 净化所有腐蚀标记 |

#### 敌人回合

```
_start_enemy_turn_sequence()
  for 每个敌人（按 action_order）:
    ├─ AI 决策（SimpleWeightAI: attack/defend 权重随机）
    ├─ 广播意图 enemy_intent_changed
    ├─ 执行动作（攻击玩家 / 给自己加护甲）
    ├─ 时间条推进 -tick（时间条敌人）
    └─ 广播 enemy_action_completed
  所有敌人完成 → start_player_turn()
```

#### 时间条机制（Boss/精英）

- 敌人有倒计时 `time_bar_start → 0`，每回合 `-tick`
- 到 0 触发 `time_bar_skill_id` 指定的技能，然后重置
- **伤害推进**：每 10 点伤害推进 3 格时间条
- **Boss 二阶段**：HP < 50% 触发，加速时间条

#### 胜负判定

- **胜利**：所有敌人死亡 → `DefeatRule.force_win()`
- **失败**：就绪牌堆空且需抽牌 / 玩家 HP ≤ 0 → `DefeatRule.force_lose()`

### 3.3 牌型→技能→效果链路

```
玩家出牌 [cards]
    │
    ▼
PatternEngine.detect(cards)          ← 识别牌型（SINGLE/PAIR/THREE/STRAIGHT/FLUSH/FULL_HOUSE/FOUR_KIND）
    │ pattern_type
    ▼
SkillResolver.get_skill_for_pattern()  ← 查技能（SINGLE 按花色查，其他从注册表查）
    │ skill: Skill (Resource)
    ▼
Skill.create_effects()               ← 创建效果实例（load script → new → setup(params)）
    │ effects: Array[BaseEffect]
    ▼
SkillResolver.resolve_played_cards()  ← 收集被动触发效果 → LIFO 逆序压栈
    │
    ▼
EffectStack.resolve_all()            ← 协程循环弹出执行（支持异步 await）
    │
    ▼
BaseEffect.execute(context)          ← 通过 BattleAPI 委托操作
    ├─ DamageEffect → BattleAPI.deal_damage()
    ├─ HealEffect   → BattleAPI.heal()
    ├─ BlockEffect  → BattleAPI.add_block()
    └─ ...
```

### 3.4 塔罗牌系统流程

```
[玩家点击 TarotPile]
  → Events.tarot_pile_clicked
  → ExplorationManager._on_tarot_pile_clicked()
  → await RunManager.reveal_next_tarot()
      ├─ tarot_state.reveal_next(deck)     ← 弹顶牌，移入 deck_consuming
      ├─ card.on_reveal_effect.apply()     ← 翻牌前效果（StatEffect）
      ├─ await _execute_tarot_manipulations()  ← 翻牌前操控（异步 EffectStack）
      └─ Events.tarot_card_revealed.emit()
  → TarotRevealAnim 播放翻牌动画（0.4s）
  → 等待玩家点击继续
  → Events.tarot_ready_to_enter_node.emit(card)
  → 进入 card.entry_node_id 对应节点

[节点链完成 → next_node_id = "$tarot_reveal"]
  → tarot_state.consume_current()         ← 当前牌移入 deck_revealed
  → 回到翻牌流程，翻下一张

[所有牌翻完 → is_stage_complete()]
  → "$stage_end" → 加载下一关 TarotDeck
  → 或 "$run_end" → 周目完成
```

### 3.5 塔罗操控效果（8 种）

| 操控类型 | 用于 | 功能 |
|---------|------|------|
| `insert_card` | 正义选项 / 隐者 | 从 hidden_cards 插入一张牌到牌堆 |
| `delay_card` | - | 当前牌延后 N 张 |
| `remove_by_tag` | - | 剔除后续牌堆中某标签所有牌 |
| `fetch_by_tag` | - | 找出某标签的牌并置顶 |
| `choose_one_of_three` | 命运之轮 | 从后续三张选一张执行，其余丢弃 |
| `skip_cards` | 战车 | 跳过后续 N 张（is_stage_end 不可跳过） |
| `copy_cards` | 倒吊人 | 复制指定 card_id 的牌插入当前牌之后 |
| `reshuffle_revealed` | 审判 | 从已翻牌中选 N 张非剧情牌放回牌堆 |

### 3.6 "牌堆即生命"机制

```
            抽牌                出牌
就绪牌堆 ────────→ 手牌 ────────→ 弃牌堆
 (draw)    ←───────              (discard)
            │  治疗(还牌)          │
            │                      │
            └────受伤弃牌──────────┘
            
            销毁效果
就绪/弃牌 ──────────→ 销毁区 (destroyed, 永久损失)

战斗结束 → sync_after_battle() 同步三堆到 CharacterStats
篝火休整 → 弃牌堆全部洗回就绪牌堆
```

| 操作 | draw_pile | discard_pile | destroyed_pile |
|------|-----------|--------------|---------------|
| 抽牌 | -1 | - | - |
| 出牌 | - | +1 | - |
| 受伤弃牌 | -N | +N | - |
| 治疗 | +N | -N | - |
| 销毁 | -1 或 - | -1 或 - | +1 |

### 3.7 存档系统

**存档时机**：进入探索节点前 / 战斗开始前（自动存档）

**存档格式**：JSON 单槽 `user://save.json`，版本 v2

**存档内容**：
```json
{
  "save_version": 2,
  "run_config_id": "gate_of_boundary",
  "run_state": { run_phase, current_node_id, tarot_state },
  "character_stats": { hp, draw_pile, discard_pile, destroyed_pile, gold, flags, pre_battle_statuses, ... }
}
```

**损坏恢复**：JSON 解析失败 / 版本不兼容 → 自动删档

### 3.8 持续性战斗前置状态

**机制**：`CharacterStats.pre_battle_statuses` 存储跨战斗持久的"每次战斗开始自动施加"的状态。

**来源**：由剧情事件通过 `StatEffect.add_pre_battle_statuses = {"divine_shield": 1}` 写入。

**执行**：`BattleController._apply_pre_battle_statuses()` 在 `_apply_hold_effects` 之后、`start_player_turn` 之前调用。

**示例**：
- 女祭司1（隐藏牌）→ 每次战斗开始获得 1 层闪避
- 皇帝牌 → 每次战斗开始获得 2 层阿瓦隆庇护
- 教皇牌三选一 → 力量 / 活力 / 荆棘（每次战斗开始获得 1 层）

---

## 四、物理文件结构

```
D:\Creation\WvsC\
│
├── project.godot                      # Godot 项目配置（版本/ autoload / 窗口 / 渲染）
├── export_presets.cfg                 # 导出预设
├── slay-the-spire-godot-framework.md  # 框架参考文档
│
├── Global/                            # Autoload 全局单例（6 个）
│   ├── events.gd                      # 事件总线（50+ 信号）
│   ├── battle_api.gd                  # 战斗 API 委托层
│   ├── run_manager.gd                 # 周目生命周期 + 场景切换
│   ├── save_manager.gd                # 存档管理
│   ├── log_manager.gd                 # 日志管理
│   └── game_config.gd                 # 全局游戏规则常量
│
├── CustomResources/                   # 自定义 Resource 类（数据模板定义）
│   ├── card_data.gd                   # 卡牌数据（id/suit/rank/card_type/special）
│   ├── character_data.gd              # 角色数据（hp/skills/jokers）
│   ├── skill_data.gd                  # 技能数据（pattern_type/target_type/effects）
│   ├── status_data.gd                 # 状态数据（max_stacks/triggers/decay）
│   ├── status_trigger.gd              # 状态触发器（PERIODIC/REACTIVE/MANUAL）
│   ├── enemy_data.gd                  # 敌人数据（hp/damage/ai/time_bar）
│   ├── battle_config.gd               # 战斗配置（enemies/layout/rewards）
│   ├── campaign_data.gd               # 剧本数据（stages 列表→deck_path 映射）
│   ├── run_config.gd                  # 周目配置（stages/character/special_pool）
│   ├── tarot_card.gd                  # 塔罗牌（arcana_index/tags/node_pool/manipulations）
│   ├── tarot_deck.gd                  # 塔罗牌堆（cards/hidden_cards/order_constraints）
│   ├── explore_node_base.gd           # 探索节点基类（id/next/background/effects）
│   ├── narrative_node.gd              # 叙事节点（narrative_text/speaker）
│   ├── choice_node.gd                 # 选择节点（event_text/options）
│   ├── battle_node.gd                 # 战斗节点（battle_config/victory_next/rewards）
│   ├── shop_node.gd                   # 商店节点（shop_data）
│   ├── settlement_node.gd             # 结算节点（stats_to_show/title）
│   ├── dice_check_node.gd             # 骰子判定节点（预留未实现）
│   ├── card_check_node.gd             # 抽牌判定节点（预留未实现）
│   ├── shop_data.gd                   # 商店数据（card_pool/prices/delete_cost）
│   ├── explore_option.gd              # 探索选项（label/condition/effect/flags/manipulations）
│   ├── condition_data.gd              # 条件数据（HAS_FLAG/GOLD_GTE/HP_GTE/MODIFIER_GTE）
│   ├── configured_effect.gd           # 配置效果（effect_script_path + params）
│   └── stat_effect.gd                 # 属性效果（gold/heal/damage/cards/flags/modifiers/pre_battle_statuses）
│
├── Core/                              # 游戏核心逻辑
│   ├── Character/character_stats.gd   # 角色运行时状态（跨战斗持久）
│   ├── Tarot/tarot_state.gd           # 塔罗牌堆运行时状态（4 个牌堆）
│   ├── Run/run_state.gd               # 周目运行时状态（run_phase/current_node）
│   ├── Turn/turn_manager.gd           # 回合管理器
│   ├── Turn/phase.gd                  # 阶段定义（TURN_START/DRAW/PLAY/DISCARD/TURN_END）
│   ├── Pattern/pattern_engine.gd      # 牌型识别引擎
│   ├── Pattern/pattern_types.gd       # 牌型类型枚举
│   ├── Skills/skill_registry.gd       # 技能注册表
│   ├── Resolver/skill_resolver.gd     # 技能结算器
│   ├── Resolver/effect_stack.gd       # 效果栈（LIFO + 协程）
│   ├── Effects/effect_base.gd         # 效果基类
│   ├── Effects/*.gd                   # 20+ 种效果脚本
│   ├── Effects/tarot_manipulation_effect.gd  # 塔罗操控（8 种类型）
│   ├── Status/status.gd               # 状态运行时实例
│   ├── Status/status_component.gd     # 状态管理组件（Node）
│   ├── Cards/card_instance.gd         # 卡牌运行时实例
│   ├── Cards/card_special_data.gd     # 特殊牌数据（hold_sequence 等）
│   ├── Cards/effect_sequence.gd       # 效果序列
│   ├── Components/*.gd                # 生命/护甲/手牌组件
│   ├── Choice/choice_service.gd       # 选择服务
│   ├── Choice/providers/*.gd          # 选择 provider（UI/自动）
│   ├── Rules/defeat_rule.gd           # 败北规则
│   └── Debug/command_processor.gd     # 调试命令处理器
│
├── Battle/                            # 战斗场景
│   ├── battle.tscn                    # 战斗场景
│   ├── battle_controller.gd           # 战斗总控制器
│   ├── player_character.tscn          # 玩家角色场景
│   ├── player_controller.gd           # 玩家控制器
│   ├── enemy.tscn                     # 敌人场景
│   ├── enemy.gd / enemy_controller.gd # 敌人控制
│   ├── ai/simple_weight_ai.gd         # 简单权重 AI
│   └── relics/bloodlust_charm.gd      # 遗物（预留）
│
├── Deck/                              # 牌堆管理
│   ├── deck_manager.gd                # 牌堆管理器（draw/discard/destroyed）
│   ├── hand_manager.gd                # 手牌管理器
│   └── deck_factory.gd                # 起始牌组生成
│
├── Scenes/                            # 场景文件
│   ├── UI/                            # 通用 UI
│   │   ├── main_menu.gd/tscn          # 主菜单（含剧本选择面板）
│   │   ├── player_hud.gd/tscn         # 玩家 HUD
│   │   ├── system_hud.gd/tscn         # 系统 HUD（F1-F5 快捷键）
│   │   ├── hand_ui.gd/tscn            # 手牌容器
│   │   ├── card_ui.gd/tscn            # 卡牌 UI
│   │   ├── pile_ui.gd/tscn            # 牌堆可视化
│   │   ├── status_bar_ui.gd           # 状态条
│   │   ├── skill_token_ui.gd          # 技能 token
│   │   ├── skill_token_state_machine.gd  # 技能 token 状态机
│   │   ├── choice_overlay.gd/tscn     # 通用选择弹窗
│   │   ├── joker_panel.gd/tscn        # 大小王面板
│   │   ├── intent_ui.gd/tscn          # 敌人意图
│   │   ├── pattern_hint_ui.gd         # 牌型提示
│   │   ├── skill_hint_ui.gd           # 技能提示
│   │   ├── log_panel.gd/tscn          # 日志面板
│   │   ├── help_panel.gd/tscn         # 帮助面板
│   │   └── situation_panel.gd/tscn    # 情况面板
│   ├── Exploration/                   # 探索系统
│   │   ├── exploration_manager.gd     # 探索管理器
│   │   ├── exploration.tscn           # 探索场景
│   │   ├── tarot_layer.gd             # 塔罗 UI 协调层
│   │   ├── tarot_pile.gd              # 塔罗牌堆按钮
│   │   ├── tarot_reveal_anim.gd       # 翻牌动画
│   │   ├── tarot_revealed_strip.gd    # 已翻牌队列
│   │   ├── narrative_panel.gd/tscn    # 叙事面板
│   │   ├── choice_panel.gd/tscn       # 选择面板
│   │   ├── shop_panel.gd/tscn         # 商店面板
│   │   └── settlement_panel.gd/tscn   # 结算面板
│   ├── Battle/                        # 战斗 UI
│   │   ├── victory_screen.gd/tscn     # 胜利/失败界面
│   │   ├── time_bar_ui.gd/tscn        # 敌人时间条
│   │   └── global_time_bar_ui.gd/tscn # 全局时间轴
│   └── CardUI/card_ui.gd/tscn         # 卡牌 UI
│
├── Data/                              # 游戏数据配置（99 个 .tres）
│   ├── Campaigns/                     # 剧本（1 个）
│   │   └── gate_of_boundary.tres      # 界之门
│   ├── Tarot/stage1_abyss_whispers/   # 第一关：深渊低语（50 个）
│   │   ├── deck.tres                  # 关卡牌堆定义
│   │   ├── cards/ (24 个)             # 22 张主牌 + 2 张隐藏牌
│   │   └── nodes/ (25 个)            # 探索节点
│   ├── Cards/ (14 个)                 # JQK 特殊牌 + 大小王
│   ├── Skills/ (14 个)                # 技能定义
│   ├── Statuses/ (11 个)              # 状态定义
│   ├── Enemies/ (4 个)                # 敌人定义
│   ├── Battles/ (4 个)                # 战斗配置
│   └── merlin.tres                    # 角色数据（梅林）
│
├── Art/                               # 美术资源
│   ├── Tarot/ (22 张)                 # 塔罗牌正面图 (0_fool ~ 21_world)
│   ├── Scene/ (5 张)                  # 场景背景 (hall/note/villager/campfire/sign)
│   ├── Status/ (10 张)                # 状态图标
│   ├── Characters/meilin.png          # 角色立绘
│   ├── Enemies/test_enemy.png         # 敌人贴图
│   ├── UI/                            # 通用 UI 资源
│   ├── Stylebox/ (3 个 .tres)         # 卡牌样式盒
│   └── simhei.ttf, pixel_rpg.ttf      # 字体
│
├── tests/                             # 测试（45 个文件）
│   ├── test_tarot_state.gd/tscn       # 塔罗状态单元测试
│   ├── test_save_load_tarot.gd/tscn   # 存档测试
│   ├── test_save_load_recovery.gd/tscn# 中断恢复测试
│   ├── test_e2e_multi_stage.gd/tscn   # 多关卡端到端
│   ├── test_e2e_tarot_flow.gd/tscn    # 塔罗流程端到端
│   ├── test_load_tres.gd              # .tres 加载验证
│   ├── integration_*.gd/tscn          # 集成测试
│   └── e2e_combat_loop.gd/tscn        # 战斗循环端到端
│
├── 开发文档/                           # 设计文档
│   ├── 设计总结.pdf                   # 游戏设计总纲
│   ├── 塔罗牌总体设计.xlsx            # 22 张牌设计表
│   ├── 塔罗牌demo.txt                 # 各牌节点设计
│   ├── 塔罗牌驱动的探索推进.txt       # 原始需求
│   └── Demo1.2现状.md                 # 上一版总结
│
└── 版本/                              # 版本备份（exe/pck）
```

---

## 五、数据配置指南

> **核心模式**：所有游戏内容都通过 `.tres` 文件配置，`.tres` 引用 `CustomResources/*.gd` 定义的 Resource 类。新增内容只需创建新的 `.tres` 文件，无需改代码。

### 5.1 数据目录统计

| 目录 | .tres 数量 | 类型 |
|------|-----------|------|
| `Data/Campaigns/` | 1 | 剧本 |
| `Data/Tarot/stage1_abyss_whispers/` | 50 | 关卡（deck + cards + nodes） |
| `Data/Cards/` | 14 | 卡牌（JQK + Joker） |
| `Data/Skills/` | 14 | 技能 |
| `Data/Statuses/` | 11 | 状态 |
| `Data/Enemies/` | 4 | 敌人 |
| `Data/Battles/` | 4 | 战斗配置 |
| `Data/merlin.tres` | 1 | 角色数据 |
| **总计** | **99** | |

### 5.2 剧本配置（CampaignData）

**路径**: `Data/Campaigns/gate_of_boundary.tres`

**示例**:
```ini
[gd_resource type="Resource" script_class="CampaignData" format=3]
[ext_resource type="Script" path="res://CustomResources/campaign_data.gd" id="1_script"]
[ext_resource type="Resource" path="res://Data/merlin.tres" id="2_char"]

[resource]
script = ExtResource("1_script")
campaign_id = "gate_of_boundary"
display_name = "界之门"
description = "一名流浪的魔术师追寻异象来到被遗忘的时空…"
character_data = ExtResource("2_char")
start_stage_id = ""
starting_gold = 0
stages = Array[Dictionary]([
  {
    "stage_id": "stage1_abyss",
    "display_name": "深渊低语",
    "deck_path": "res://Data/Tarot/stage1_abyss_whispers/deck.tres",
    "description": "荒芜村庄调查 — 22张大阿尔卡那",
  },
])
```

**字段说明**:
- `campaign_id`: 剧本唯一 ID
- `display_name` / `description`: 主菜单显示
- `character_data`: 引用角色 .tres
- `stages`: 关卡列表，每项含 `stage_id` / `display_name` / `deck_path`（指向 TarotDeck .tres）

**新增关卡**：在 `stages` 数组中添加一项，指向新的 `deck.tres`。

### 5.3 关卡牌堆配置（TarotDeck）

**路径**: `Data/Tarot/<关卡名>/deck.tres`

**示例**（省略部分 ext_resource）:
```ini
[gd_resource type="Resource" script_class="TarotDeck" format=3]
[ext_resource type="Script" path="res://CustomResources/tarot_deck.gd" id="1_script"]
[ext_resource type="Resource" path=".../cards/card_magician.tres" id="card_1"]
# ... 22 张牌的 ext_resource ...
[ext_resource type="Resource" path=".../cards/card_death_1.tres" id="hidden_1"]
[ext_resource type="Resource" path=".../cards/card_priestess_1.tres" id="hidden_2"]

[resource]
script = ExtResource("1_script")
deck_id = "demo_stage1"
display_name = "荒芜村庄调查"
description = "Demo 1.2 完整周目 — 22 张大阿尔卡那"
cards = [ExtResource("card_1"), ..., ExtResource("card_22")]
hidden_cards = [ExtResource("hidden_1"), ExtResource("hidden_2")]
order_constraints = Array[Dictionary]([
  {"before": "stage1_priestess", "after": "stage1_lovers"},
  {"before": "stage1_lovers", "after": "stage1_justice"},
  {"before": "stage1_justice", "after": "stage1_star"},
])
```

**字段说明**:
- `cards`: 22 张主牌（首张 `is_stage_start=true`，末张 `is_stage_end=true`）
- `hidden_cards`: 隐藏牌（不参与初始洗牌，由操控效果插入）
- `order_constraints`: 洗牌顺序约束（`before` 必须在 `after` 之前翻开）

### 5.4 塔罗牌配置（TarotCard）

**路径**: `Data/Tarot/<关卡名>/cards/card_xxx.tres`

**示例**（战车，含操控效果）:
```ini
[gd_resource type="Resource" script_class="TarotCard" format=3]
[ext_resource type="Script" path="res://CustomResources/tarot_card.gd" id="1_script"]
[ext_resource type="Texture2D" path="res://Art/Tarot/7_chariot.png" id="2_art"]
[ext_resource type="Resource" path=".../nodes/chariot_skip.tres" id="node_1"]
[ext_resource type="Script" path="res://CustomResources/configured_effect.gd" id="3_cfg_script"]

[sub_resource type="Resource" id="Manip_1"]
script = ExtResource("3_cfg_script")
effect_script_path = "res://Core/Effects/tarot_manipulation_effect.gd"
params = {
"manipulation_type": "skip_cards",
"count": 3,
}

[resource]
script = ExtResource("1_script")
card_id = "stage1_chariot"
display_name = "战车"
major_arcana_index = 7
description = "通往山岗的捷径 — 跳过三张牌"
art_texture = ExtResource("2_art")
is_stage_start = false
is_stage_end = false
is_story = false
entry_node_id = "chariot_skip"
tags = PackedStringArray("movement")
node_pool = [ExtResource("node_1")]
on_reveal_manipulations = Array[ExtResource("3_cfg_script")]([SubResource("Manip_1")])
```

**字段说明**:
- `card_id` / `display_name` / `major_arcana_index`(0-21): 身份
- `is_stage_start` / `is_stage_end`: 首尾牌标记
- `is_story`: 剧情牌标记（影响审判重洗/命运之轮三选一）
- `entry_node_id`: 翻牌后进入的第一个节点
- `tags`: 标签（用于操控效果筛选：`narrative`/`choice`/`battle`/`shop`/`elite`/`boss`/`event`/`hidden` 等）
- `node_pool`: 本牌绑定的所有节点实例
- `on_reveal_effect`: 翻牌时对 CharacterStats 应用的 StatEffect
- `on_reveal_manipulations`: 翻牌时执行的塔罗操控效果数组

### 5.5 探索节点配置

#### 叙事节点（NarrativeNode）

**路径**: `Data/Tarot/<关卡名>/nodes/prologue.tres`

```ini
[gd_resource type="Resource" script_class="NarrativeNode" format=3]
[ext_resource type="Script" path="res://CustomResources/narrative_node.gd" id="1_script"]
[ext_resource type="Texture2D" path="res://Art/Scene/hall.png" id="2_bg"]

[resource]
script = ExtResource("1_script")
id = "prologue"
display_name = "圆桌厅堂"
narrative_text = "你是一名流浪的魔术师…【第一关 · 深渊低语】"
speaker = "旁白"
background = ExtResource("2_bg")
next_node_id = "$tarot_reveal"
completion_flags = PackedStringArray("investigation_started")
```

#### 选择节点（ChoiceNode，含操控）

**路径**: `Data/Tarot/<关卡名>/nodes/justice_event.tres`

```ini
[gd_resource type="Resource" script_class="ChoiceNode" format=3]
[ext_resource type="Script" path="res://CustomResources/choice_node.gd" id="1_script"]
[ext_resource type="Texture2D" path="res://Art/Scene/villager.png" id="2_bg"]
[ext_resource type="Script" path="res://CustomResources/explore_option.gd" id="3_opt_script"]
[ext_resource type="Script" path="res://CustomResources/stat_effect.gd" id="4_eff_script"]
[ext_resource type="Script" path="res://CustomResources/configured_effect.gd" id="5_cfg_script"]

# 选项1 "离开" → 插入死神1
[sub_resource type="Resource" id="Manip_1_1"]
script = ExtResource("5_cfg_script")
effect_script_path = "res://Core/Effects/tarot_manipulation_effect.gd"
params = {"manipulation_type": "insert_card", "card_id_to_insert": "stage1_death_1", "position": "top"}

[sub_resource type="Resource" id="Opt_1"]
script = ExtResource("3_opt_script")
label = "离开（他们似乎已无法挽救）"
sets_flags = PackedStringArray("justice_chose_leave")
on_select_manipulations = Array[ExtResource("5_cfg_script")]([SubResource("Manip_1_1")])

# 选项2 "救助" → 销毁2张牌 + 插入女祭司1
[sub_resource type="Resource" id="Eff_2"]
script = ExtResource("4_eff_script")
destroy_random_cards = 2
set_flags = PackedStringArray("justice_chose_save")

[sub_resource type="Resource" id="Manip_2_1"]
script = ExtResource("5_cfg_script")
effect_script_path = "res://Core/Effects/tarot_manipulation_effect.gd"
params = {"manipulation_type": "insert_card", "card_id_to_insert": "stage1_priestess_1", "position": "top"}

[sub_resource type="Resource" id="Opt_2"]
script = ExtResource("3_opt_script")
label = "救助（冒着风险尝试救治他们）"
effect = SubResource("Eff_2")
sets_flags = PackedStringArray("justice_chose_save")
on_select_manipulations = Array[ExtResource("5_cfg_script")]([SubResource("Manip_2_1")])

[resource]
script = ExtResource("1_script")
id = "justice_event"
display_name = "濒死的村民"
event_text = "你遇到了一些村民，状态不太好…"
background = ExtResource("2_bg")
next_node_id = "$tarot_reveal"
options = Array[ExtResource("3_opt_script")]([SubResource("Opt_1"), SubResource("Opt_2")])
```

#### 战斗节点（BattleNode）

**路径**: `Data/Tarot/<关卡名>/nodes/boss.tres`

```ini
[gd_resource type="Resource" script_class="BattleNode" format=3]
[ext_resource type="Script" path="res://CustomResources/battle_node.gd" id="1_script"]
[ext_resource type="Resource" path="res://Data/Battles/boss_tentacle.tres" id="2_cfg"]

[resource]
script = ExtResource("1_script")
id = "boss"
display_name = "千面之魔的触须"
battle_config = ExtResource("2_cfg")
victory_next_node = "settlement"
defeat_next_node = ""
rewards_gold = 30
```

#### 节点上的 StatEffect

叙事/选择节点可通过 `on_enter_effect` 配置 StatEffect，直接修改 CharacterStats：

| StatEffect 字段 | 作用 | 示例 |
|-----------------|------|------|
| `gold_change` | 金币变化 | `5`（获得 5 金币） |
| `heal_amount` | 跨战斗治疗 | `12`（回复 12 HP） |
| `damage_amount` | 跨战斗受伤 | `3`（扣 3 HP） |
| `add_cards` | 向牌库添加卡牌 | `[ExtResource("hearts_q")]` |
| `discard_from_draw` | 从就绪牌堆弃 N 张 | `2` |
| `destroy_random_cards` | 随机销毁 N 张牌 | `2` |
| `set_flags` | 设置角色标记 | `PackedStringArray("met_eileen")` |
| `add_modifiers` | 属性修正 | `{"cards_per_turn": 1}` |
| `add_pre_battle_statuses` | 持续性战斗前置状态 | `{"divine_shield": 1}` |

### 5.6 卡牌配置（CardData）

**路径**: `Data/Cards/clubs_j.tres`

```ini
[gd_resource type="Resource" script_class="CardData" format=3 uid="uid://dektgsb853og8"]
[ext_resource type="Script" path="res://CustomResources/card_data.gd" id="1"]
[ext_resource type="Script" path="res://Core/Cards/card_special_data.gd" id="2"]
[ext_resource type="Script" path="res://Core/Cards/effect_sequence.gd" id="3"]
[ext_resource type="Script" path="res://CustomResources/configured_effect.gd" id="4"]
[ext_resource type="Resource" path="res://Data/Statuses/thorns.tres" id="5_thorns"]

[sub_resource type="Resource" id="Effect_1"]
script = ExtResource("4")
effect_script_path = "res://Core/Effects/apply_status_effect.gd"
params = {"stacks": 1, "status_data": ExtResource("5_thorns")}

[sub_resource type="Resource" id="Seq_1"]
script = ExtResource("3")
effects = Array[ExtResource("4")]([SubResource("Effect_1")])

[sub_resource type="Resource" id="Special_1"]
script = ExtResource("2")
hold_sequence = SubResource("Seq_1")

[resource]
script = ExtResource("1")
id = "clubs_j"
suit = 2              # 0=♠ 1=♥ 2=♣ 3=♦
rank = 11             # J=11 Q=12 K=13
card_type = 1         # 0=NORMAL 1=PASSIVE_HOLD 2=PASSIVE_TRIGGER 3=ACTIVE
display_name = "♣J"
description = "持有型：战斗开始时，获得 1 层荊棘。"
tags = PackedStringArray("jqk", "club")
special = SubResource("Special_1")
```

**卡牌类型**:
- `NORMAL`: A-10 基础牌（运行时动态生成，无 .tres）
- `PASSIVE_HOLD`: 持有型（进牌库即生效，如 ♣J 荆棘）
- `PASSIVE_TRIGGER`: 被动型（作为牌型一部分打出时触发）
- `ACTIVE`: 主动型（作为单张打出时提供额外技能）
- `BIG_JOKER` / `SMALL_JOKER`: 大小王

### 5.7 技能配置（SkillData）

**路径**: `Data/Skills/single_diamond.tres`

```ini
[gd_resource type="Resource" script_class="Skill" format=3 uid="uid://laj3xvdcvn0g"]
[ext_resource type="Script" path="res://CustomResources/skill_data.gd" id="1_skill"]
[ext_resource type="Script" path="res://CustomResources/configured_effect.gd" id="2_config"]

[sub_resource type="Resource" id="CFG"]
script = ExtResource("2_config")
effect_script_path = "res://Core/Effects/block_effect.gd"
params = {"amount": 1}

[resource]
script = ExtResource("1_skill")
id = "single_diamond"
skill_name = "钻石护体"
description = "♦ 单张：获得 2 点护甲。"
pattern_type = 1       # 1=SINGLE 2=PAIR 3=THREE 4=STRAIGHT 5=FLUSH 6=FULL_HOUSE 7=FOUR_KIND
target_type = 1        # 0=SELF 1=PLAYER 2=SINGLE_ENEMY 3=ALL_ENEMIES
effects = Array[ExtResource("2_config")]([SubResource("CFG")])
```

**ConfiguredEffect 通用模式**:
```
effect_script_path = "res://Core/Effects/<效果脚本>.gd"
params = { "amount": N, "status_data": ExtResource(...), ... }
```

### 5.8 状态配置（StatusData）

**路径**: `Data/Statuses/thorns.tres`

```ini
[gd_resource type="Resource" script_class="StatusData" format=3 uid="uid://ccs72lubv0u2h"]
[ext_resource type="Script" path="res://CustomResources/status_data.gd" id="1_data"]
[ext_resource type="Script" path="res://CustomResources/status_trigger.gd" id="2_trigger"]
[ext_resource type="Script" path="res://CustomResources/configured_effect.gd" id="3_config"]

[sub_resource type="Resource" id="ReflectDamage"]
script = ExtResource("3_config")
effect_script_path = "res://Core/Effects/damage_effect.gd"
params = {"amount": 1}

[sub_resource type="Resource" id="ThornsTrigger"]
script = ExtResource("2_trigger")
trigger_type = 1                    # 0=PERIODIC 1=REACTIVE 2=MANUAL
signal_name = "damage_dealt"        # 监听的信号
effects = Array[ExtResource("3_config")]([SubResource("ReflectDamage")])

[resource]
script = ExtResource("1_data")
id = "thorns"
status_name = "荆棘"
description = "受到伤害时，每层对伤害来源反弹 1 点伤害。"
max_stacks = 5
stack_behavior = 0                  # 0=REFRESH 1=STACK
disposition = 0                     # 0=POSITIVE 1=NEGATIVE 2=NEUTRAL
triggers = Array[ExtResource("2_trigger")]([SubResource("ThornsTrigger")])
decays_caster_turn = true           # 释放者回合开始时 -1 层
```

**已配置状态（11 个）**:

| 状态 | ID | 效果 | 触发 |
|------|-----|------|------|
| 力量 | strength | 每层伤害+1 | 被动（DamageEffect 读取） |
| 易伤 | vulnerable | 受伤+50% | 被动 |
| 中毒 | poison | 每层每回合1点 | PERIODIC(turn_start) |
| 荆棘 | thorns | 受击反弹1点/层 | REACTIVE(damage_dealt) |
| 狂暴 | berserk | 每层每回合3点 | PERIODIC |
| 活力 | vigor | 每层多摸1张 | 被动 |
| 压力 | pressure | 每层手牌上限-1 | 被动 |
| 闪避 | divine_shield | 免疫下一次伤害 | 被动（BattleAPI 优先检查） |
| 抑制 | suppress | 无法打非单张牌型 | 被动 |
| 虚损 | fraying | 每层少摸1张 | 被动 |
| 阿瓦隆庇护 | avalon_protection | 受伤-1/层 | 被动 |

### 5.9 敌人配置（EnemyData）

**路径**: `Data/Enemies/boss_tentacle.tres`

```ini
[gd_resource type="Resource" script_class="EnemyData" format=3]
[ext_resource type="Script" path="res://CustomResources/enemy_data.gd" id="1_enemy"]

[resource]
script = ExtResource("1_enemy")
id = "boss_tentacle"
enemy_name = "千面之魔触须"
max_hp = 50
base_damage = 3
ai_attack_weight = 4      # AI 攻击权重（4:1 = 80% 攻击）
ai_defend_weight = 1
description = "千面之魔的延伸触须…"
time_bar_start = 12       # 时间条初始值（-1=无时间条）
time_bar_tick = 1         # 每回合减少量
time_bar_skill_id = "boss_mind_blast"  # 到 0 触发的技能
```

### 5.10 战斗配置（BattleConfig）

**路径**: `Data/Battles/villager_battle.tres`

```ini
[gd_resource type="Resource" script_class="BattleConfig" format=3]
[ext_resource type="Script" path="res://CustomResources/battle_config.gd" id="1_config"]
[ext_resource type="Resource" path="res://Data/Enemies/villager.tres" id="3_villager"]

[resource]
script = ExtResource("1_config")
battle_id = "villager_battle"
battle_type = 0            # 0=普通 1=精英 2=Boss
display_name = "被侵蚀的村民"
description = "两个被侵蚀的村民挡住了去路。这是教学战斗。"
enemies = [ExtResource("3_villager"), ExtResource("3_villager")]  # 敌人列表
can_flee = true
gold_reward_min = 5
gold_reward_max = 5
drops_relic = false
```

### 5.11 角色配置（CharacterData）

**路径**: `Data/merlin.tres`

```ini
[gd_resource type="Resource" script_class="CharacterData" format=3]
[ext_resource type="Script" path="res://CustomResources/character_data.gd" id="1_char"]
[ext_resource type="Resource" path="res://Data/Cards/joker_big.tres" id="2_big"]
[ext_resource type="Resource" path="res://Data/Cards/joker_small.tres" id="3_small"]
[ext_resource type="Resource" path="res://Data/Skills/merlin_pair_heal.tres" id="4_pair"]
[ext_resource type="Resource" path="res://Data/Skills/merlin_straight_dmg.tres" id="5_straight"]
[ext_resource type="Resource" path="res://Data/Skills/merlin_flush_shield.tres" id="6_flush"]

[resource]
script = ExtResource("1_char")
id = "merlin"
display_name = "梅林"
base_hp = 60
big_joker = ExtResource("2_big")
little_joker = ExtResource("3_small")
exclusive_skills = [ExtResource("4_pair"), ExtResource("5_straight"), ExtResource("6_flush")]
base_cards_per_turn = 5
base_max_hand_size = 8
initial_hand_size = 5
base_gold = 0
```

### 5.12 数据配置速查表

| 要新增什么 | 在哪创建 | 引用什么 | 注意事项 |
|-----------|---------|---------|---------|
| 新剧本 | `Data/Campaigns/<name>.tres` | CharacterData + stages[] | 主菜单 `CAMPAIGNS` 数组需添加引用 |
| 新关卡 | `Data/Tarot/<stage_name>/deck.tres` | 24 张 CardData + 25 个 NodeData | 首尾牌需 `is_stage_start/end=true` |
| 新塔罗牌 | `Data/Tarot/<stage>/cards/card_xxx.tres` | Art/Tarot/*.png + NodeData | `is_story` 影响审判/命运之轮 |
| 新节点 | `Data/Tarot/<stage>/nodes/xxx.tres` | 背景图 + 可选 StatEffect | 组末 `next_node_id="$tarot_reveal"` |
| 新敌人 | `Data/Enemies/<name>.tres` | - | `time_bar_start=-1` 表示无时间条 |
| 新战斗 | `Data/Battles/<name>.tres` | EnemyData[] | BattleNode 引用此 .tres |
| 新技能 | `Data/Skills/<name>.tres` | ConfiguredEffect[] | `pattern_type` 决定触发牌型 |
| 新状态 | `Data/Statuses/<name>.tres` | StatusTrigger[] + ConfiguredEffect[] | 触发类型决定何时执行 |
| 新卡牌(JQK) | `Data/Cards/<suit>_<rank>.tres` | CardSpecialData + EffectSequence | `card_type` 决定持有/被动/主动 |

---

## 六、其他

### 6.1 当前已实现内容统计

| 类别 | 数量 | 说明 |
|------|------|------|
| 剧本 | 1 | 界之门 |
| 关卡 | 1 | 深渊低语（22 张大牌 + 2 张隐藏牌） |
| 探索节点 | 25 | 9 叙事 + 7 选择 + 5 战斗 + 1 商店 + 1 结算 + 2 预留 |
| 卡牌 | 14 .tres + 40 动态 | JQK(12) + 大小王(2) + A-10 基础(动态生成) |
| 技能 | 14 | 5 单张 + 6 牌型 + 3 梅林专属 |
| 状态 | 11 | 力量/易伤/中毒/荆棘/狂暴/活力/压力/闪避/抑制/虚损/阿瓦隆庇护 |
| 敌人 | 4 | 村民/深潜者/狂热祭司/Boss触须 |
| 战斗配置 | 4 | 教学/普通/精英/Boss |
| 角色 | 1 | 梅林 |
| 效果类型 | 20+ | damage/heal/draw/discard/block/strip_block/apply_status/cleanse/scry/corruption/cycle/tarot_manipulation 等 |
| 塔罗操控 | 8 种 | insert/delay/remove_by_tag/fetch_by_tag/choose_one_of_three/skip_cards/copy_cards/reshuffle_revealed |

### 6.2 已知缺口

| 缺口 | 严重性 | 说明 |
|------|--------|------|
| 能量系统 | 中 | 设计文档未提及，STS 有能量条限制出牌 |
| 遗物系统 | 中 | `relics` 数组存在但无实际效果 |
| 战斗奖励 UI | 高 | 胜利后无卡牌/遗物/金币选择界面 |
| 圆桌厅堂 | 中 | 设计文档提到的核心地点未实现 |
| 备牌堆系统 | 中 | 设计文档提到的备牌堆未实现 |
| CardCheckNode | 低 | 预留未实现 |
| DiceCheckNode | 低 | 预留未实现 |
| 输入映射 | 中 | `[input]` 部分为空 |
| UI 管理器 | 低 | 无统一 UI 栈 |
| 下一关内容 | - | 世界牌结算显示"下一关即将开启"，暂无第二关 |

### 6.3 测试套件

| 测试文件 | 类型 | 状态 |
|---------|------|------|
| `test_tarot_state.gd` | 单元测试（13 个） | ✅ ALL PASS |
| `test_e2e_multi_stage.gd` | 多关卡端到端 | ✅ ALL PASS |
| `test_save_load_tarot.gd` | 存档恢复 | ✅ ALL PASS |
| `test_save_load_recovery.gd` | 中断恢复到通关 | ✅ ALL PASS |
| `test_load_tres.gd` | .tres 加载验证 | ✅ ALL PASS |
| `test_e2e_tarot_flow.gd` | 塔罗流程端到端 | ⚠️ 旧测试（期望旧 6 张牌配置） |
| `test_pattern_engine.gd` | 牌型识别 | ✅ |
| `test_effect_stack.gd` | 效果栈 | ✅ |
| `test_turn_manager.gd` | 回合管理 | ✅ |
| `integration_*.gd` | 集成测试（5 个） | ✅ |
| `e2e_combat_loop.gd` | 战斗循环端到端 | ✅ |

### 6.4 代码风格

遵循 STS（Slay the Spire）教程风格：

| 规范 | 说明 |
|------|------|
| 文件名 | `snake_case.gd` |
| 类名 | `PascalCase`（`class_name XxxYyy`） |
| 信号 | 过去式 / `_requested` 后缀（`card_played`, `battle_over_screen_requested`） |
| 回调 | `_on_` 前缀（`_on_card_played`） |
| 私有方法 | `_` 前缀（`_do_something`） |
| 常量 | `SCREAMING_SNAKE` |
| 数据 | `extends Resource` |
| 行为 | `extends RefCounted` / `extends Node` |
| 分层 | UI 层 / 编排层 / 数据规则层，通过 Events 信号解耦 |

### 6.5 运行方式

```bash
# 编辑器中运行
# 用 Godot 4.7 打开 D:\Creation\WvsC\project.godot

# 命令行运行游戏
Godot_v4.6.1-stable_win64_console.exe --path D:\Creation\WvsC

# 命令行运行测试
Godot_v4.6.1-stable_win64_console.exe --headless --path D:\Creation\WvsC res://tests/test_tarot_state.tscn

# 语法检查
Godot_v4.6.1-stable_win64_console.exe --headless --check-only --script "res://Global/run_manager.gd" --path D:\Creation\WvsC
```

### 6.6 开发工作流建议

**新增关卡内容的标准流程**:

1. 在 `Data/Tarot/<新关卡名>/` 下创建目录结构（`cards/` + `nodes/` + `deck.tres`）
2. 创建节点 .tres 文件（叙事/选择/战斗/商店等）
3. 创建塔罗牌 .tres 文件，引用对应节点
4. 创建 `deck.tres`，引用所有牌 + 配置顺序约束
5. 在 `Data/Campaigns/gate_of_boundary.tres` 的 `stages` 数组中添加新关卡
6. 运行 `test_load_tres.gd` 验证 .tres 加载正确
7. 在编辑器中检查 .tres 文件的 UID 分配

**新增敌人/战斗的标准流程**:

1. 在 `Data/Enemies/` 创建敌人 .tres
2. 在 `Data/Battles/` 创建战斗 .tres，引用敌人
3. 在战斗节点的 `battle_config` 字段引用战斗 .tres
