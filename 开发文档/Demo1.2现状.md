# Demo 1.2 现状总结

> 本文档基于对 WvsC 项目代码库的完整扫描，结合《设计总结.pdf》中的设计原则，输出当前版本（Demo 1.1 → 1.2 过渡期）的实现现状。
>
> **生成日期**: 2026-08-18
> **Godot 版本**: 4.7
> **主场景**: `res://Scenes/UI/main_menu.tscn`

---

## 目录

- [一、项目概述与设计原则](#一项目概述与设计原则)
- [二、全局架构](#二全局架构)
- [三、战斗系统现状](#三战斗系统现状)
- [四、探索/章节系统现状](#四探索章节系统现状)
- [五、塔罗牌系统现状](#五塔罗牌系统现状)
- [六、游戏内容资产盘点](#六游戏内容资产盘点)
- [七、缺口与待完善项](#七缺口与待完善项)

---

## 一、项目概述与设计原则

### 1.1 游戏定位

本游戏是一款以**卡牌对战为核心的肉鸽（Roguelike）策略游戏**。玩家在一个充满不稳定性的幻想世界中，利用手中的卡牌应对战斗与事件。核心机制围绕**牌型组合、资源管理（牌库）、独特伤害/生命系统**展开。

**关键词**: 卡牌、肉鸽、构筑

### 1.2 核心玩法机制（设计原则）

#### 卡牌与技能

- **初始牌库**: 40 张（四花色 A-10，承担最基础卡牌效果）
- **J/Q/K**: 核心效果牌（持有型/被动型/主动型三种模板）
- **双王**: 角色奥义牌（小王=被动，大王=特殊牌型触发技能）
- **牌库上限**: 108 张
- **牌型**: 单张/对子/三条/葫芦/四条/同花/顺子（每回合非单张限用一次）
- **单张模板**: ♠=伤害 / ♥=治疗 / ♣=削弱护甲 / ♦=增加护甲

#### 伤害与生命系统（牌堆即生命）

- **就绪牌堆** = 当前剩余血量
- **弃牌堆** = 已消耗血量
- **就绪 + 弃牌** = 血量上限
- **销毁牌** = 永久损失上限
- **普通伤害**: 从就绪牌堆弃置等量牌，或从弃牌堆销毁等量牌
- **精神伤害**: 牌被打了 DEBUFF 标记（抽到后结束摸牌/打出需额外弃牌）
- **治疗**: 从弃牌堆底部洗混指定数量牌放回就绪牌堆底部
- **战败**: 就绪+弃牌均空时再受伤 / 就绪牌堆空时需抽牌

#### 战斗流程

- 轮流回合制，玩家回合七阶段：回合开始 → 摸牌(3张) → 自由出牌1 → 牌型打出 → 自由出牌2 → 弃牌(上限5) → 回合结束
- 敌人有出牌牌堆和牌型技能，按优先级选择技能
- 精英/Boss 有时间条，特定节点打断回合进行额外动作
- **排除**: 暂不支持响应、康、连锁等复杂互动

#### 流程结构

- **剧本 ⊆ 关 ⊆ 幕**：一个剧本=一周目，一关包含若干幕，一幕=若干节点
- **节点类型**: 普通/选择/鉴定/战斗等
- **战非比**: 战斗:非战斗 ≈ 7:3
- **非战斗**: 遭遇（奖励/探索/解密）+ 剧情（NPC/角色扮演）
- **地图**: 仅逻辑地图，无可视化地图；探索路线随机拼接或通过地图牌堆翻牌揭示
- **圆桌厅堂**: 核心地点，玩家在此交流/交易/强化

#### 世界观

玩家作为法师穿梭到回响礼堂的神秘时空，规则由"初始建立者"制定但已断代。法师们在此探索、与魔物斗争、寻找回家方法。画风：神秘、混乱、微弱秩序、偶尔恶搞。

### 1.3 版本演进

| 版本 | 重点 |
|------|------|
| Demo 1.0 | 战斗系统 + 扁平节点序列探索 |
| Demo 1.1 | 引入塔罗牌驱动探索（v2），多关架构，存档 v2 |
| Demo 1.2 | **当前过渡期**，准备拓展塔罗牌内容 |

---

## 二、全局架构

### 2.1 项目配置

**文件**: `project.godot`

- **Godot 版本**: 4.7
- **窗口**: 1920×1080，canvas_items 拉伸，expand 比例，vsync 强制
- **主场景**: `main_menu.tscn`
- **输入映射**: **空**（无键盘/手柄映射配置）
- **GDScript 警告**: `unused_signal=0`（未使用信号不警告）

### 2.2 Autoload 全局单例（6 个）

| 名称 | 路径 | 职责 |
|------|------|------|
| `Events` | `Global/events.gd` | 全局事件总线（50+ 信号） |
| `BattleAPI` | `Global/battle_api.gd` | 战斗 API 委托层 |
| `ChoiceService` | `Core/Choice/choice_service.gd` | 选择服务 |
| `RunManager` | `Global/run_manager.gd` | 周目生命周期 + 场景切换中枢 |
| `SaveManager` | `Global/save_manager.gd` | 存档管理 |
| `Log` | `Global/log_manager.gd` | 日志管理 |

### 2.3 事件总线（架构核心）

**文件**: `Global/events.gd`（198 行）

所有系统通过 `Events` 信号解耦，无直接引用。按模块分组的信号：

| 模块 | 信号数量 | 代表信号 |
|------|---------|---------|
| 卡牌交互 | ~20 | `card_played`, `skill_cast_requested`, `pattern_updated` |
| 玩家流程 | ~9 | `player_hand_drawn`, `hand_selection_started`, `player_died` |
| 牌堆 | ~4 | `card_drawn`, `deck_count_changed`, `destroy_count_changed` |
| 敌人流程 | ~6 | `enemy_intent_changed`, `enemy_time_bar_triggered`, `enemy_died` |
| 回合阶段 | ~4 | `turn_started`, `phase_changed`, `phase_advance_requested` |
| 战斗结果 | ~6 | `damage_dealt`, `heal_applied`, `battle_over_screen_requested` |
| 探索系统 | ~9 | `narrative_displayed`, `node_entered`, `run_completed`, `shop_closed` |
| 塔罗牌 | ~8 | `tarot_card_revealed`, `tarot_pile_clicked`, `tarot_stage_completed` |

### 2.4 配置系统三层分离

| 配置 | 文件 | 性质 | 职责 |
|------|------|------|------|
| `GameConfig` | `Global/game_config.gd` | 全局规则常量 | 抽牌数/手牌上限/起始牌堆/回合参数 |
| `BattleConfig` | `CustomResources/battle_config.gd` | 数据驱动 Resource | 单场战斗敌人/布局/奖励 |
| `RunConfig` | `CustomResources/run_config.gd` | 数据驱动 Resource | 周目角色/塔罗牌组/关卡序列 |

**GameConfig 关键参数**:
```gdscript
cards_per_turn := 5          # 每回合抽牌数
max_hand_size := 8           # 手牌上限
starting_deck_size := 40     # 初始牌堆
patterns_per_turn := 1       # 非单张牌型每回合次数
lose_on_empty_draw := true   # 就绪牌堆空判负
```

### 2.5 存档系统

**文件**: `Global/save_manager.gd`（179 行）

- **格式**: JSON 单槽存档，路径 `user://save.json`
- **版本**: `save_version = 2`（Demo 1.1）
- **存档内容**: `save_version`, `timestamp`, `run_config_id`, `run_state`, `character_stats`
- **自动存档时机**: 进入探索/战斗节点时
- **读档时机**: 主菜单"加载游戏"按钮
- **损坏恢复**: JSON 解析失败 / 版本不兼容 → 自动删档
- **测试覆盖**: ❌ **无**（`tests/` 下无存档相关测试，但 `test_save_load_tarot.gd` / `test_save_load_recovery.gd` 存在并验证存档流程）

### 2.6 日志系统

**文件**: `Global/log_manager.gd`（179 行）

- **两级日志**: `Log.s(msg, category)` 简略 / `Log.d(msg)` 详细
- **输出**: `print()` 控制台 + `LogPanel` UI 面板
- **LogPanel**: 由 LogManager 在 root 下实例化，跨场景持久
- **`battle_log_ui.gd`**: 存在但未被引用（疑似废弃文件）

### 2.7 UI 框架

**目录**: `Scenes/UI/`（23 个 .gd 文件）

| 分类 | 组件 | 现状 |
|------|------|------|
| 菜单 | `main_menu.gd` | ✅ 完整 |
| HUD | `player_hud.gd`, `system_hud.gd`, `enemy_hud.gd`, `pile_ui.gd`, `status_bar_ui.gd`, `status_bar_entry.gd` | ⚠️ `enemy_hud.gd` 极简（空 `_ready`） |
| 交互 | `hand_ui.gd`, `choice_overlay.gd`, `joker_panel.gd`, `intent_ui.gd` | ✅ 完整 |
| 提示 | `skill_hint_ui.gd`, `pattern_hint_ui.gd`, `log_panel.gd`, `help_panel.gd`, `situation_panel.gd` | ✅ 完整 |
| 状态机 | `skill_token_state_machine.gd`, `skill_token_state.gd`, `skill_token_idle_state.gd`, `skill_token_targeting_state.gd` | ✅ 完整（Idle → Targeting 切换） |

**UI 管理器**: ❌ **不存在**统一的 UI 管理器或 UI 栈。场景切换靠 `get_tree().change_scene_to_file()`。

**场景切换流程**:
```
MainMenu → (新游戏/加载) → exploration.tscn
                            ↓ (进入战斗节点)
                            battle.tscn
                            ↓ (战斗结束)
                            exploration.tscn
                            ↓ (周目结束)
                            main_menu.tscn
```

---

## 三、战斗系统现状

### 3.1 战斗场景结构

**文件**: `Battle/battle.tscn`

```
Battle (battle_controller.gd)
├── BattlefieldLayer (Node2D)
│   ├── Background (Sprite2D)
│   ├── PlayerCharacter (player_character.tscn) @ (300, 400)
│   │   └── Sprite + StatusBarUI
│   ├── EffectsContainer (Node2D)
│   └── EnemyContainer (Node2D) — 动态生成敌人
├── GlobalTimeBarUI (global_time_bar_ui.tscn)
├── PlayerHUD (player_hud.tscn)
├── EnemyHUD (enemy_hud.tscn)
├── SystemHUD (system_hud.tscn)
├── Log (log.tscn)
├── TurnManager (turn_manager.gd)
└── PlayerController (player_controller.gd)
```

**Enemy 节点** (`Battle/enemy.tscn`): `Enemy (Node2D)` → `EnemyController` + `EnemyUI`

### 3.2 BattleAPI 公共接口

**文件**: `Global/battle_api.gd`（272 行）

| 接口 | 功能 |
|------|------|
| `deal_damage(source, target, amount, type)` | 伤害结算（闪避 → 护甲 → 生命） |
| `deal_damage_ignore_block(...)` | 无视护甲伤害 |
| `player_take_damage_async(source, amount)` | 玩家受伤（异步，含弃牌选择） |
| `heal(amount, context)` | 治疗（弃牌堆 → 就绪牌堆） |
| `add_block(target, amount)` | 增加护甲 |
| `strip_block(target, amount)` | 削弱护甲 |
| `draw_cards(count, context)` | 抽牌 |

**结算优先级**: 神圣之盾(divine_shield) → 护甲 → 生命；腐蚀惩罚效果减半。

### 3.3 回合系统

**文件**: `Core/Turn/turn_manager.gd`, `Core/Turn/phase.gd`

**Phase 枚举**:
```gdscript
enum PlayerPhase {
    TURN_START,  # 回合开始（结算 Buff/Debuff）
    DRAW,        # 抽牌
    PLAY,        # 出牌（非单张每回合一次）
    DISCARD,     # 弃牌（超上限则弃）
    TURN_END,    # 回合结束
}
```

**流转**: `TURN_START → DRAW → PLAY → DISCARD → TURN_END → 敌方回合 → TURN_START`

### 3.4 CTB 时间条机制

**文件**: `Scenes/Battle/global_time_bar_ui.gd`, `time_bar_ui.gd`

- 敌人有时间条 (`time_bar_start → 0`)，每回合 `-tick`，到 0 触发技能后复位
- 画面上方统一进度条，token 从右向左移动
- **Boss 二阶段**: HP < 50% 触发，加速时间条 + AI 更激进
- **伤害推进**: 每 10 点伤害推进 3 格时间条

**敌人时间条字段** (`enemy_data.gd`):
```gdscript
time_bar_start: int = -1     # -1 = 无时间条
time_bar_tick: int = 1
time_bar_skill_id: String = ""
has_phase_two: bool
phase_two_hp_ratio: float = 0.5
```

### 3.5 卡牌/手牌系统

**文件**: `Deck/deck_manager.gd`, `Deck/hand_manager.gd`

**DeckManager 三堆结构**:
```gdscript
draw_pile       # 就绪牌堆（抽牌来源）
discard_pile    # 弃牌堆
destroyed_pile  # 销毁区（永久损失）
```

**HandManager**:
- `can_add_card()` 当前恒返回 true（MVP 暂不设限）
- `get_max_hand_size()` 动态计算：基础 8 + 修正器
- **压力状态**: 每层手牌上限 -1
- **♦J 持有效果**: 手牌上限 +1
- 理牌: rank 降序，同 rank 按花色 ♠♥♣♦

**抽牌修正**:
- 活力(vigor): 每层多摸 1 张
- 虚损(fraying): 每层少摸 1 张
- 腐蚀惩罚: 抽到腐蚀牌额外弃 1 张

### 3.6 技能系统

**文件**: `Core/Skills/skill_registry.gd`, `CustomResources/skill_data.gd`

**SkillData 字段**:
```gdscript
id, skill_name, description
pattern_type: PatternTypes.Type    # 绑定牌型
target_type: TargetType            # SELF/PLAYER/SINGLE_ENEMY/ALL_ENEMIES
rarity: Rarity                     # COMMON/UNCOMMON/RARE/LEGENDARY
effects: Array[ConfiguredEffect]   # 效果配置列表
```

**技能链路**:
```
PatternEngine.detect(cards) → 识别牌型
  → SkillResolver.get_skill_for_pattern(pattern, cards) → 查找技能
    → skill.create_effects() → 创建效果实例
      → 逆序压入 EffectStack (LIFO)
        → effect_stack.resolve_all() → 执行结算
```

**已注册技能（14 个）**:

| 牌型 | 技能 | 效果 |
|------|------|------|
| 单张 | single_slash/spade/heart/club/diamond | 基础伤害/治疗/护甲/易伤 |
| 对子 | pair_double_strike | 3 点伤害 |
| 对子 | merlin_pair_heal | 6 点治疗 + 抽 1 张（梅林专属） |
| 三条 | three_great_bash | 6 点伤害 |
| 顺子 | straight_storm_blade | 8 点伤害 |
| 顺子 | merlin_straight_dmg | 奥术飞弹（梅林专属） |
| 同花 | flush_element_burst | 10 点伤害 |
| 同花 | merlin_flush_shield | 元素护盾（梅林专属） |
| 葫芦 | full_house_iron_assault | 12 点伤害 |
| 四条 | four_kind_ruin_fist | 15 点伤害 |

### 3.7 效果系统

**文件**: `Core/Effects/effect_base.gd`, `Core/Resolver/effect_stack.gd`

**BaseEffect 基类**:
```gdscript
class_name BaseEffect extends RefCounted
var params: Dictionary = {}   # 静态配置
func setup(p: Dictionary)     # 接收参数
func execute(context)         # 子类实现
```

**效果不直接修改世界状态，通过 BattleAPI 委托。**

**EffectStack (LIFO)**:
- 协程化 `resolve_all()`，支持异步效果
- 执行中可动态压入新效果（连锁机制）

**已实现效果（13 类）**:

| 效果 | 文件 | 职责 |
|------|------|------|
| damage_effect | damage_effect.gd | 物理伤害（吃 Strength/Vulnerable/护甲） |
| dot_damage_effect | dot_damage_effect.gd | DoT 伤害（无视护甲） |
| heal_effect | heal_effect.gd | 治疗（弃牌堆 → 牌堆） |
| draw_effect | draw_effect.gd | 额外抽牌 |
| discard_effect | discard_effect.gd | 弃牌 |
| block_effect | block_effect.gd | 增加护甲 |
| strip_block_effect | strip_block_effect.gd | 削弱护甲 |
| apply_status_effect | apply_status_effect.gd | 施加状态 |
| cleanse_effect | cleanse_effect.gd | 净化 |
| scry_effect | scry_effect.gd | 检视牌堆顶 + 入手牌 |
| corruption_effect | corruption_effect.gd | 腐蚀 |
| cycle_effect | cycle_effect.gd | 弃 X 抽 X |
| tarot_manipulation_effect | tarot_manipulation_effect.gd | 塔罗操控 |

**ConfiguredEffect**: 数据驱动配置
```gdscript
effect_script_path: String  # 效果脚本路径
params: Dictionary          # 效果参数
```

**StatEffect**: 探索系统专用（非战斗），直接修改 CharacterStats
```gdscript
gold_change, heal_amount, damage_amount
add_cards: Array[CardData]
discard_from_draw: int
set_flags: PackedStringArray
add_modifiers: Dictionary
```

### 3.8 状态系统

**文件**: `Core/Status/status.gd`, `status_component.gd`, `CustomResources/status_data.gd`, `status_trigger.gd`

**架构**:
```
StatusData (配置模板) → create_instance() → Status (运行时实例)
                                              ↓ attach to
                                          StatusComponent (管理器)
                                              ↓ listen to
                                          Events (信号)
```

**三种触发类型**:
- **PERIODIC**: 监听 `turn_started` / `phase_changed`
- **REACTIVE**: 连接 `damage_dealt` / `heal_applied` / `cards_drawn`
- **MANUAL**: 外部调用 `trigger_manual(trigger_id)`

**衰减机制**: `tick_decay`（周期衰减） + `decays_caster_turn`（回合衰减） + `decay_delay`（跳过首次）

**已配置状态（11 个）**:

| 状态 | ID | 效果 | 衰减 |
|------|-----|------|------|
| 力量 | strength | 每层伤害 +1 | 释放者回合 -1 |
| 易伤 | vulnerable | 受伤 +50% | 释放者回合 -1 |
| 中毒 | poison | 每层每回合 1 点伤害 | tick_decay=1 |
| 荆棘 | thorns | 受击反弹 1 点/层 | 释放者回合 -1 |
| 狂暴 | berserk | 每层每回合 3 点伤害 | 不衰减 |
| 活力 | vigor | 每层每回合多摸 1 张 | 释放者回合 -1 |
| 压力 | pressure | 每层手牌上限 -1 | - |
| 闪避 | divine_shield | 免疫下一次伤害 | 释放者回合 -1 |
| 抑制 | suppress | 无法打出非单张牌型 | - |
| 虚损 | fraying | 每层少摸 1 张 | - |
| 阿瓦隆庇护 | avalon_protection | 受伤 -1/层 | - |

### 3.9 敌人 AI

**文件**: `Battle/enemy_controller.gd`, `CustomResources/enemy_data.gd`

**SimpleWeightAI**: 基于权重的 attack/defend 决策（默认 75% 攻击）

**EnemyData 字段**:
```gdscript
id, enemy_name, max_hp, base_damage
ai_attack_weight: int = 3
ai_defend_weight: int = 1
time_bar_start, time_bar_tick, time_bar_skill_id
has_phase_two, phase_two_hp_ratio, phase_two_time_bar_growth
```

**已配置敌人（4 个）**:

| 敌人 | HP | 伤害 | 特性 |
|------|-----|------|------|
| 村民 villager | 8 | 2 | 普通敌人，无时间条 |
| 深潜者 deep_one | - | - | - |
| 狂热祭司 fanatic_priest | - | - | 精英 |
| Boss 触须 boss_tentacle | 50 | 3 | 时间条 12，二阶段 50% HP |

**已配置战斗（4 场）**:

| 战斗 | 配置 |
|------|------|
| villager_battle | 2x 村民（教学） |
| villager_deepone_battle | 村民 + 深潜者 |
| elite_priest_battle | 精英祭司 |
| boss_tentacle | Boss 触须（时间条） |

### 3.10 战斗结算

**文件**: `Scenes/Battle/victory_screen.gd`

- **显示**: 胜利/失败标题 + 回合数/承受伤害/销毁卡牌/最终牌库
- **结算**: 手牌移入弃牌堆，同步牌堆到 CharacterStats
- **回血**: 非战斗内自动，篝火/事件节点执行 `heal_outside_combat()`
- **回调**: `RunManager.on_battle_resolved()` → 返回探索流程

### 3.11 角色属性

**文件**: `Core/Character/character_stats.gd`（492 行）

```gdscript
character_id, display_name
stage_index, loop_count        # 关卡/周目
max_hp, current_hp             # 生命
draw_pile, discard_pile, destroyed_pile  # 牌堆三件套
skills: Array[Skill]           # 技能
big_joker, little_joker        # 大小王
bonus_damage, bonus_heal       # J 持有效果
base_cards_per_turn := 5       # 每回合抽牌
base_max_hand_size := 8        # 手牌上限
modifiers: Dictionary          # 动态修正器
gold, relics                   # 经济 & 遗物
flags: Array[String]           # 标记
statistics: Dictionary         # 统计
```

### 3.12 战斗循环完整流程

```
1. 战斗开始
   ├── 加载 BattleConfig
   ├── 初始化 CharacterStats（牌堆跨战斗持久）
   ├── 初始化玩家组件（Life/Block/Status/HandCard）
   ├── 生成敌人节点
   ├── 持有型 JQK 效果压入 EffectStack
   └── 开始玩家回合

2. 玩家回合循环
   TURN_START → 衰减状态 / 活力虚损检查
   DRAW       → 抽 cards_per_turn（活力+N，虚损-N）/ 腐蚀检查
   PLAY       → 选牌识别牌型 → 查技能 → 结算效果
                （非单张每回合限一次，抑制状态阻止）
   DISCARD    → 压力降上限 / ♦J 加上限 / 弃牌至上限
   TURN_END   → 净化腐蚀标记

3. 敌方回合
   ├── 时间条 -tick
   ├── BattleController 编排每个敌人动作
   │   ├── AI 决策（attack/defend）
   │   ├── 广播意图
   │   ├── 执行动作
   │   └广播下一回合意图
   └── 结束 → 下一玩家回合

4. 战斗结束
   ├── 胜利: 所有敌人死亡
   ├── 失败: 玩家死亡 / 抽牌失败
   ├── 结算界面
   ├── 同步牌堆
   └── 回调 RunManager
```

---

## 四、探索/章节系统现状

### 4.1 探索主流程

**文件**: `Scenes/Exploration/exploration_manager.gd`

**状态机**:
```gdscript
enum State {
    IDLE,
    IN_NARRATIVE,
    IN_CHOICE,
    IN_BATTLE,
    IN_SHOP,
    COMPLETE,
    AWAITING_TAROT_REVEAL,   # Demo 1.1 新增
}
```

**核心结论**: **塔罗牌是章节推进的唯一驱动机制**。无传统 Slay the Spire 那样的节点地图选择界面。

**流程链**:
```
_run_ready()
  ├─ 有 _last_battle_result → _on_battle_returned()
  └─ 否则 → _enter_current_phase()
              ├─ AWAITING_TAROT_REVEAL → 自动翻首张(新关) / 等待玩家点击牌堆
              ├─ IN_NODE → _enter_current_node()
              └─ COMPLETE → run_completed.emit()

_enter_current_node()
  ├─ 检查 can_enter() 条件
  ├─ 自动存档
  ├─ 执行 on_enter_effect
  └─ 按节点类型分发 → _enter_narrative/choice/battle/shop/settlement()

_advance_to(node_id)
  ├─ 执行 on_exit_effect
  ├─ RunManager.run_state.advance_to(node_id)
  └─ node_id 以 "$" 开头 → 塔罗指令 → _enter_current_phase()
     否则 → _enter_current_node()
```

**塔罗指令系统**（`Core/Run/run_state.gd`）:
- `$tarot_reveal` — 组末节点完成，消化当前牌，等翻下一张
- `$stage_end` — 关卡结束，切换下一关
- `$run_end` — 周目结束

### 4.2 探索场景节点树

**文件**: `Scenes/Exploration/exploration.tscn`

```
ExplorationManager (Node2D)
├── BackgroundLayer (CanvasLayer, layer=0)
│   └── Background (TextureRect)
├── NarrativePanel
├── ChoicePanel
├── ShopPanel
├── SettlementPanel
├── SystemHUD
└── TarotLayer (CanvasLayer, layer=10)
    ├── TarotPile (TextureButton)
    │   └── CountLabel
    ├── TarotRevealedStrip (Control)
    └── TarotRevealAnim (Control)
        ├── CardTexture, CardNameLabel, CardDescLabel, ClickHintLabel
```

### 4.3 节点类型系统

**文件**: `CustomResources/explore_node_base.gd`（基类，82 行）

**基类字段**:
```gdscript
id, display_name, description
next_node_id: String               # 默认后继
required_flags: PackedStringArray  # 进入条件
background: Texture2D
on_enter_effect: StatEffect
on_exit_effect: StatEffect
completion_flags: PackedStringArray

func can_enter(stats) -> bool
func has_enter_effect() -> bool
func has_exit_effect() -> bool
```

**7 个节点子类**:

| 类名 | 文件 | 职责 | 状态 |
|------|------|------|------|
| `NarrativeNode` | narrative_node.gd | 纯叙事/过场 | ✅ |
| `ChoiceNode` | choice_node.gd | 事件抉择 | ✅ |
| `BattleNode` | battle_node.gd | 触发战斗 | ✅ |
| `ShopNode` | shop_node.gd | 商店 | ✅ |
| `SettlementNode` | settlement_node.gd | 周目结算 | ✅ |
| `CardCheckNode` | card_check_node.gd | 抽牌判定 | ❌ 预留未实现 |
| `DiceCheckNode` | dice_check_node.gd | 骰子判定 | ❌ 预留未实现 |

**与塔罗牌的关系**: 一张塔罗牌 → 绑定 `entry_node_id` + `node_pool`（可含多个节点，按 `next_node_id` 串联）。**不是 1:1 对应，而是 TarotCard 包含 NodePool**。

### 4.4 UI 面板

| 面板 | 触发 | 发出信号 |
|------|------|---------|
| `NarrativePanel` | `Events.narrative_displayed` | `narrative_continue_requested` |
| `ChoicePanel` | `_enter_choice()` → `show_choices(node)` | `event_choice_selected(index)` |
| `ShopPanel` | `_enter_shop()` → `show_shop(node)` | `shop_closed` |
| `SettlementPanel` | `_enter_settlement()` → `show_settlement(node)` | `run_completed` |

**ConditionData 双保险**: ChoicePanel 隐藏/禁用不满足条件选项 + ExplorationManager 二次检查。

### 4.5 商店系统

**文件**: `CustomResources/shop_data.gd`（66 行），`shop_node.gd`，`shop_panel.gd`

```gdscript
card_pool: Array[CardData]     # 可购买卡牌池
card_prices: Array[int]        # 对应价格
card_sale_index: int = -1      # 打折卡索引
card_sale_ratio: float = 0.5   # 打折力度
delete_cost: int = 5           # 删卡基础价格
max_deletes: int = 2           # 最多删卡次数
delete_cost_growth: int = 25   # 每次涨价
relic_pool: Array = []         # 遗物（预留）
```

**货币**: "知识碎片"（gold）
**现状**: ✅ 完整实现，可买卡、可删卡、有涨价机制

### 4.6 条件系统

**文件**: `CustomResources/condition_data.gd`（65 行）

```gdscript
enum Comparison {
    HAS_FLAG, NOT_HAS_FLAG,
    GOLD_GTE, GOLD_LTE,
    HP_GTE, HP_LTE,
    MODIFIER_GTE, MODIFIER_LTE,
}
```

**用途**: 节点进入条件 + 选项过滤条件

### 4.7 选项系统

**文件**: `CustomResources/explore_option.gd`（42 行）

```gdscript
label, description
condition: ConditionData         # null=始终可选
hides_if_unmet: bool = true
effect: StatEffect               # 选择后执行
sets_flags: PackedStringArray    # 选择后设置的标记
next_node_id: String             # 空=用节点默认
```

### 4.8 多章节支持

**文件**: `Core/Run/run_state.gd`, `tests/test_e2e_multi_stage.gd`

**过渡机制**:
```gdscript
if d == "$stage_end":
    var next_idx = tarot_state.current_stage_index + 1
    if next_idx >= run_config.stages.size():
        run_phase = RunPhase.COMPLETE              # 末关 → 周目结束
    else:
        tarot_state.start_stage(next_stage, ...)  # 进入下一关
        run_phase = RunPhase.AWAITING_TAROT_REVEAL
```

**现状**: ✅ 架构完整，测试 `test_e2e_multi_stage.gd` 验证通过。但 `_build_test_run_config()` 目前只构造单关。

### 4.9 周目管理

**RunManager** (`Global/run_manager.gd`, 628 行):
- 持有 `run_state` / `character_stats` / `_pending_battle_node` / `_last_battle_result`
- 职责: 周目生命周期 + 场景切换调度 + 战斗奖励发放 + 塔罗牌操作

**RunConfig** (`CustomResources/run_config.gd`, 158 行):
```gdscript
run_id, display_name
character_data: CharacterData     # 角色原型
nodes: Array[ExploreNodeBase]     # v1 扁平节点（DEPRECATED）
stages: Array[TarotDeck]          # v2 多关塔罗牌组
start_stage_id: String
special_tarot_pool: Array[TarotCard]  # 周目级特殊牌池
starting_gold: int = 0
max_deck_size: int = 108
```

### 4.10 结算界面

**SettlementNode** 显示:
- 标题/副标题
- 统计: battles_won, battles_fought, total_damage_taken, cards_destroyed
- 最终牌库张数 + 金币余额
- 解锁提示

---

## 五、塔罗牌系统现状

### 5.1 数据层

#### TarotCard

**文件**: `CustomResources/tarot_card.gd`（124 行）

```gdscript
# 身份
card_id: String                    # 如 "stage1_magician"
display_name: String               # 如 "魔术师"
major_arcana_index: int = -1       # 大阿尔卡那 0-21
description: String                # 翻牌后面板描述

# 视觉
art_texture: Texture2D             # 正面图
back_texture: Texture2D            # 背面图

# 流程
entry_node_id: String              # 翻牌后跳转的第一个节点
is_stage_start: bool = false       # 本关起始牌（每副仅1张）
is_stage_end: bool = false         # 本关末张牌（每副仅1张）

# 标签（用于操控效果筛选）
tags: PackedStringArray            # "narrative"/"choice"/"battle"/"shop"/"elite"/"boss"/"event"/"tutorial"

# 翻开前效果
on_reveal_effect: StatEffect       # 翻牌时对 CharacterStats 应用的效果

# 翻开时牌堆操控效果
on_reveal_manipulations: Array[ConfiguredEffect]

# 节点池
node_pool: Array[ExploreNodeBase]  # 本牌对应的节点链所有节点
```

**注意**: 设计文档中提及 `card_tag` 字段，代码中实际为 `tags: PackedStringArray`。命名不一致，功能相同。

#### TarotDeck

**文件**: `CustomResources/tarot_deck.gd`（147 行）

```gdscript
deck_id: String                    # 关卡唯一 id
display_name: String               # 关卡显示名
description: String

cards: Array[TarotCard]            # 所有候选牌（未洗前固定顺序）
hidden_cards: Array[TarotCard]     # 不参与初始洗牌，可被 insert_card 动态插入
order_constraints: Array[Dictionary]  # [{"before": id_a, "after": id_b}, ...]

stage_complete_effect: StatEffect  # 关末自动执行
```

### 5.2 状态层

**文件**: `Core/Tarot/tarot_state.gd`

**4 个牌堆**:
```gdscript
deck_pending: Array[String]        # 待抽牌堆（顶在数组末尾）
deck_consuming: Array[String]      # 已翻未消化
deck_revealed: Array[String]       # 已消化历史
discarded_in_stage: Array[String]  # 被操控效果剔除
```

**其他字段**:
```gdscript
current_stage_index: int
current_card_id: String
special_tarot_pool: Array[TarotCard]  # 周目级特殊牌池（移除式）
stage_rng: RandomNumberGenerator      # 本关 RNG（基于 run_seed）
```

**洗牌算法**（`_shuffle_with_constraints`）:
1. `is_stage_start` 固定首位，`is_stage_end` 固定末位
2. 其余入 middle_pool
3. Fisher-Yates + 拒绝采样（100 次）
4. 检查 `order_constraints`，第一个满足的接受
5. 100 次内未找到 → 退化用原顺序
6. 组装: `[end, ...middle_reversed, start]`（`pop_back` 弹顶）

**抽牌逻辑**:
```gdscript
func reveal_next(deck: TarotDeck) -> TarotCard:
    var card_id = deck_pending.pop_back()  # 弹顶
    deck_consuming.push_back(card_id)       # 移入"已翻未消化"
    current_card_id = card_id
    return card
```

**存档支持**: `export_save()` / `load_from_save()` 完整支持周目中断恢复。

### 5.3 操控效果

**文件**: `Core/Effects/tarot_manipulation_effect.gd`（288 行）

**5 种操控类型（框架全部实现）**:

| 类型 | 方法 | 功能 | params |
|------|------|------|--------|
| `insert_card` | `_do_insert_card()` | 额外加入一张牌 | `card_id_to_insert`, `position: top/bottom/random` |
| `delay_card` | `_do_delay_card()` | 当前牌延后 N 张 | `delay_by: int` |
| `remove_by_tag` | `_do_remove_by_tag()` | 剔除后续牌堆中某标签所有牌 | `tag`, `scope: remaining` |
| `fetch_by_tag` | `_do_fetch_by_tag()` | 找出某标签的牌并置顶 | `tag`, `count: int` |
| `choose_one_of_three` | `_do_choose_three()` | 从后续三张选一张执行 | 无 |

### 5.4 翻牌流程

**文件**: `Global/run_manager.gd:301-320`

```
玩家点击 TarotPile
  ↓
Events.tarot_pile_clicked
  ↓
ExplorationManager._on_tarot_pile_clicked()
  ↓
RunManager.reveal_next_tarot()
  ├─ reveal_next() 弹顶获取 TarotCard
  ├─ card.on_reveal_effect.apply(character_stats)  [翻牌前效果]
  ├─ await _execute_tarot_manipulations(card)      [翻牌前操控，异步]
  └─ Events.tarot_card_revealed.emit()             [广播]
  ↓
TarotRevealAnim._on_card_revealed() → play()
  ├─ 全屏显示卡牌正面
  ├─ 翻转动画 0.4s (scale:x 0→1 + 淡入)
  ├─ 显示"点击继续"
  └─ await _clicked
  ↓
Events.tarot_ready_to_enter_node.emit(card)
  ↓
ExplorationManager._on_tarot_ready_to_enter()
  ↓
进入 entry_node_id 对应节点
```

### 5.5 UI 层

**目录**: `Scenes/Exploration/`

| 脚本 | 职责 |
|------|------|
| `tarot_pile.gd` (80 行) | 右下角可点击牌堆按钮，显示剩余牌数，AWAITING_TAROT_REVEAL 时闪烁 |
| `tarot_layer.gd` (117 行) | UI 协调层（CanvasLayer），监听 tarot 信号协调三个子组件 |
| `tarot_reveal_anim.gd` (109 行) | 全屏翻牌动画（翻转 0.4s + 等待点击） |
| `tarot_revealed_strip.gd` (156 行) | 右侧已翻牌队列，入场动画从 Pile 位置 Tween 飞到 slot |

### 5.6 22 张大牌实现状态

**关键发现**: Demo 1.1 **仅实际配置了 6 张牌**（单关），其余 16 张仅有设计文档描述或框架支持，无 `.tres` 资源文件。

#### Demo 1.1 实际配置（6 张）

| Index | 牌名 | card_id | tags | 操控效果 | 状态 |
|-------|------|---------|------|---------|------|
| I | 魔术师 | stage1_magician | narrative/tutorial | 无 | ✅ 完全实现（is_stage_start） |
| VII | 战车 | stage1_chariot | choice/battle | `fetch_by_tag("shop", 1)` | ✅ 完全实现 |
| VIII | 力量 | stage1_strength | battle/elite | 无 | ✅ 完全实现 |
| IX | 隐者 | stage1_hermit | shop | 无 | ✅ 完全实现 |
| XVI | 高塔 | stage1_tower | narrative | 无 | ✅ 完全实现 |
| XXI | 世界 | stage1_world | battle/boss/final | 无 | ✅ 完全实现（is_stage_end） |

#### 22 张大牌完整状态表

| Index | 牌名 | 设计 | 代码 | 资源 | 状态 |
|-------|------|------|------|------|------|
| 0 | 愚者 | 📋 | ❌ | ❌ | 仅设计，未实现 |
| I | 魔术师 | ✅ | ✅ | ✅ | Demo 使用 |
| II | 女祭司 | 📋 | ❌ | ❌ | 仅设计 |
| III | 女皇 | 📋 | ❌ | ❌ | 仅设计 |
| IV | 皇帝 | 📋 | ❌ | ❌ | 仅设计 |
| V | 教皇 | 📋 | ❌ | ❌ | 仅设计 |
| VI | 恋人 | 📋 | ❌ | ❌ | 仅设计 |
| VII | 战车 | ✅ | ✅ | ✅ | Demo 使用 |
| VIII | 力量 | ✅ | ✅ | ✅ | Demo 使用 |
| IX | 隐者 | ✅ | ✅ | ✅ | Demo 使用 |
| X | 命运之轮 | 📋 | ⚠️ 框架 | ❌ | `choose_one_of_three` 框架有 |
| XI | 正义 | 📋 | ❌ | ❌ | 仅设计 |
| XII | 倒吊人 | 📋 | ⚠️ 框架 | ❌ | `insert_card` 框架有 |
| XIII | 死神 | 📋 | ❌ | ❌ | 仅设计 |
| XIV | 节制 | 📋 | ❌ | ❌ | 仅设计 |
| XV | 恶魔 | 📋 | ❌ | ❌ | 仅设计 |
| XVI | 高塔 | ✅ | ✅ | ✅ | Demo 使用 |
| XVII | 星星 | 📋 | ❌ | ❌ | 仅设计 |
| XVIII | 月亮 | 📋 | ❌ | ❌ | 仅设计 |
| XIX | 太阳 | 📋 | ❌ | ❌ | 仅设计 |
| XX | 审判 | 📋 | ⚠️ 框架 | ❌ | `remove_by_tag` 框架有 |
| XXI | 世界 | ✅ | ✅ | ✅ | Demo 使用（is_stage_end） |

**统计**:
- ✅ 完全实现: **6 张**
- ⚠️ 框架已实现但无配置: **3 张**（命运之轮/倒吊人/审判）
- ❌ 仅设计文档: **13 张**

### 5.7 测试覆盖

| 文件 | 行数 | 覆盖 |
|------|------|------|
| `test_tarot_state.gd` | 399 | 13 个单元测试：洗牌/抽牌/消费/5种操控/save-load |
| `test_e2e_tarot_flow.gd` | 200 | 端到端：6 张牌完整流程，战车 fetch_by_tag 验证 |
| `test_save_load_tarot.gd` | 131 | 存档恢复 + v1 旧版拒绝 + 损坏 JSON 拒绝 |

---

## 六、游戏内容资产盘点

### 6.1 数量统计

| 类别 | 数量 | 说明 |
|------|------|------|
| 卡牌（基础） | 40 张 | 4 花色 × A-10，运行时动态生成 |
| 卡牌（JQK） | 12 张 | 4 花色 × J/Q/K，.tres 文件 |
| 卡牌（大小王） | 2 张 | joker_small, joker_big |
| 技能 | 14 个 | 5 单张 + 9 牌型（含 3 个梅林专属） |
| 状态 | 11 个 | 力量/易伤/中毒/荆棘/狂暴/活力/压力/闪避/抑制/虚损/阿瓦隆庇护 |
| 敌人 | 4 个 | 村民/深潜者/狂热祭司/Boss触须 |
| 战斗配置 | 4 场 | 教学/普通/精英/Boss |
| 角色 | 1 个 | 梅林 (merlin.tres) |
| 塔罗牌（已配置） | 6 张 | Demo 1.1 单关 |
| 塔罗牌（设计） | 22 张 | 大阿尔卡那 0-21 |
| 效果类型 | 13 类 | damage/dot/heal/draw/discard/block/strip_block/apply_status/cleanse/scry/corruption/cycle/tarot_manipulation |
| 节点类型 | 5 实现 + 2 预留 | Narrative/Choice/Battle/Shop/Settlement + CardCheck/DiceCheck(未实现) |

### 6.2 卡牌系统

**CardData 字段** (`CustomResources/card_data.gd`):
```gdscript
id, suit (0-3), rank (1-13)
card_type: NORMAL/PASSIVE_HOLD/PASSIVE_TRIGGER/ACTIVE/BIG_JOKER/SMALL_JOKER
display_name, description, tags
special: CardSpecialData  # JQK/Joker 特殊行为
```

**花色枚举**: 0=♠SPADE, 1=♥HEART, 2=♣CLUB, 3=♦DIAMOND

**deck_factory.gd**:
- 基础 40 张 A-10 运行时动态生成（无 .tres）
- JQK 通过 `preload` 硬编码引用（避免导出后 DirAccess 扫描问题）
- 大小王独立于牌组，由 CharacterStats 持有

**JQK 效果模板**:
- **持有型**: 进牌库即生效（如 ♥J: 治疗效果+1）
- **被动型**: 作为非单张牌型一部分打出时触发（如 ♣K: 伤害转真实伤害）
- **主动型**: 作为单张打出时提供额外技能（如 ♦Q: 检视牌堆顶3张）

**大小王**:
- `joker_small.tres`: 战斗开始获得阿瓦隆庇护
- `joker_big.tres`: 单张打出时抽 3 张牌

### 6.3 角色数据

**文件**: `Data/merlin.tres`

**CharacterData 字段** (`CustomResources/character_data.gd`):
- 角色身份、初始属性、专属技能、大小王
- 目前仅 1 个角色：梅林

### 6.4 美术资源

**目录**: `Art/`

| 文件 | 用途 |
|------|------|
| `main_theme.tres` | 主主题 |
| `card_base_stylebox.tres` | 卡牌基础样式 |
| `card_hover_stylebox.tres` | 卡牌悬停样式 |
| `card_drag_stylebox.tres` | 卡牌拖拽样式 |
| `white_sprite_material.tres` | 通用材质 |

**缺失**: 塔罗牌美术资源（`Art/Tarot/*.png`）在设计文档中规划，但当前未发现实际文件。

---

## 七、缺口与待完善项

### 7.1 战斗系统

| 缺口 | 严重性 | 说明 |
|------|--------|------|
| 手牌上限强制 | 中 | `can_add_card()` 恒 true，应接入 `get_max_hand_size()` |
| 能量系统 | 中 | 设计文档未提及，但 Slay the Spire 有，需确认是否需要 |
| 遗物系统 | 中 | `relics` 数组存在但无实际效果 |
| 战斗奖励 UI | 高 | 胜利后无卡牌/遗物/金币选择界面 |
| Boss 技能注册 | 中 | `time_bar_skill_id` 引用但技能未定义 |
| 压力/抑制状态验证 | 低 | 数据存在但实际效果需验证 |

### 7.2 探索系统

| 缺口 | 严重性 | 说明 |
|------|--------|------|
| CardCheckNode | 低 | 预留未实现，注释说 Demo 1.0 暂不 |
| DiceCheckNode | 低 | 预留未实现 |
| 多关配置 | 高 | 架构支持多关，但 `_build_test_run_config()` 只造单关 |
| 节点地图 UI | - | 设计明确"无可视化地图"，非缺口 |

### 7.3 塔罗牌系统

| 缺口 | 严重性 | 说明 |
|------|--------|------|
| 16 张牌资源 | 高 | 22 张中仅 6 张有 .tres 配置 |
| 操控效果配置 | 高 | 5 种框架已实现，仅战车实际使用 |
| 塔罗牌美术 | 中 | `Art/Tarot/*.png` 规划但未发现 |
| `card_tag` vs `tags` 命名 | 低 | 设计文档与代码命名不一致 |
| 愚者(0) 起始牌 | 低 | 设计愚者为 start，Demo 用魔术师 |

### 7.4 基础设施

| 缺口 | 严重性 | 说明 |
|------|--------|------|
| 输入映射 | 中 | `[input]` 部分为空 |
| UI 管理器/栈 | 中 | 无统一 UI 管理，场景切换靠 change_scene |
| EnemyHUD | 中 | `enemy_hud.gd` 极简（空 `_ready`） |
| 存档单元测试 | 低 | 有 `test_save_load_*` 但覆盖可加强 |
| 废弃文件清理 | 低 | `battle_log_ui.gd` 未被引用 |

### 7.5 设计文档对齐

| 设计文档要求 | 当前实现 |
|-------------|---------|
| 初始牌库 40 张 | ✅ 4 花色 A-10 |
| JQK 持有/被动/主动三型 | ✅ 数据模型支持 |
| 双王奥义 | ✅ 大小王独立系统 |
| 牌库上限 108 | ✅ RunConfig.max_deck_size |
| 牌型每回合一次 | ✅ patterns_per_turn = 1 |
| 牌堆即生命 | ✅ 就绪+弃牌+销毁三堆 |
| 精神伤害 DEBUFF | ⚠️ 腐蚀惩罚部分实现 |
| 7 阶段玩家回合 | ✅ 5 阶段（自由出牌1/2合并到 PLAY） |
| 敌人时间条 | ✅ Boss 实现 |
| 圆桌厅堂 | ❌ 未实现 |
| 备牌堆系统 | ❌ 未实现 |
| 装备/战利品 | ❌ 未实现 |
| 多结局 | ❌ 未实现 |

---

## 附录：核心文件索引

| 模块 | 关键文件 |
|------|---------|
| 全局 | `Global/events.gd`, `Global/battle_api.gd`, `Global/run_manager.gd`, `Global/save_manager.gd`, `Global/log_manager.gd`, `Global/game_config.gd` |
| 战斗 | `Battle/battle.tscn`, `Battle/battle_controller.gd`, `Battle/player_controller.gd`, `Battle/enemy_controller.gd` |
| 回合 | `Core/Turn/turn_manager.gd`, `Core/Turn/phase.gd` |
| 技能 | `Core/Skills/skill_registry.gd`, `Core/Resolver/skill_resolver.gd`, `Core/Pattern/pattern_engine.gd`, `Core/Pattern/pattern_types.gd` |
| 效果 | `Core/Effects/effect_base.gd`, `Core/Resolver/effect_stack.gd`, `Core/Effects/*.gd` |
| 状态 | `Core/Status/status.gd`, `Core/Status/status_component.gd`, `CustomResources/status_data.gd`, `CustomResources/status_trigger.gd` |
| 角色 | `Core/Character/character_stats.gd`, `CustomResources/character_data.gd`, `Data/merlin.tres` |
| 牌堆 | `Deck/deck_manager.gd`, `Deck/hand_manager.gd`, `Deck/deck_factory.gd` |
| 探索 | `Scenes/Exploration/exploration_manager.gd`, `Scenes/Exploration/exploration.tscn` |
| 节点 | `CustomResources/explore_node_base.gd`, `CustomResources/narrative_node.gd`, `CustomResources/choice_node.gd`, `CustomResources/battle_node.gd`, `CustomResources/shop_node.gd`, `CustomResources/settlement_node.gd` |
| 塔罗 | `Core/Tarot/tarot_state.gd`, `CustomResources/tarot_card.gd`, `CustomResources/tarot_deck.gd`, `Core/Effects/tarot_manipulation_effect.gd` |
| 塔罗 UI | `Scenes/Exploration/tarot_pile.gd`, `Scenes/Exploration/tarot_layer.gd`, `Scenes/Exploration/tarot_reveal_anim.gd`, `Scenes/Exploration/tarot_revealed_strip.gd` |
| 数据资源 | `Data/Cards/*.tres`, `Data/Skills/*.tres`, `Data/Statuses/*.tres`, `Data/Enemies/*.tres`, `Data/Battles/*.tres` |
| 测试 | `tests/test_tarot_state.gd`, `tests/test_e2e_tarot_flow.gd`, `tests/test_save_load_tarot.gd`, `tests/test_e2e_multi_stage.gd` |
