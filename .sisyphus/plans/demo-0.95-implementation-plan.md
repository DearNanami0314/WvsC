# Demo 0.95 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans.
> Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在现有单场战斗框架内，完成数据填充 + 系统增强 + 新机制，打造一场完整的、有深度的Boss战体验。Demo 0.95 = 可玩的"核心战斗完成版"，不涉及关卡流程/商店/事件系统（留给1.0）。

**范围边界：**
- ✅ 数据配置（技能/卡牌/敌人/状态）
- ✅ 多敌人同时上场 & 战斗布局
- ✅ 敌方AI增强（时间条、腐蚀施加、Boss二阶段）
- ✅ 腐蚀Debuff系统
- ✅ 梅林专属技能 + 双王Joker牌
- ✅ 基础结算界面
- ❌ 关卡/剧本/流程引擎 → Demo 1.0
- ❌ 商店/经济系统 → Demo 1.0
- ❌ 事件/叙事系统 → Demo 1.0
- ❌ 音效/视觉特效/存档 → Post-Demo

**架构原则：** 不新增核心架构模块，所有工作在现有系统内扩展。Skill/Effect/Status/Enemy 全部数据驱动。

**Tech Stack:** Godot 4.7, GDScript, Resource(.tres) 数据驱动

---

## 文件结构总览

### 现有文件修改
```
Battle/
  battle.tscn                    # 改为多敌人布局
  battle_controller.gd           # 支持多敌人、时间条监听
  enemy_controller.gd            # 支持时间条、腐蚀施加、二阶段
  enemy.tscn                     # 保留，可复用
Core/
  Effects/
    effect_base.gd               # 新增辅助方法
  Resolver/
    skill_resolver.gd            # 支持梅林专属技能映射（可选）

CustomResources/
  enemy_data.gd                  # 扩展：时间条、特殊技能列表、阶段配置

Scenes/
  UI/
    system_hud.gd                # 新增时间条UI控制
    system_hud.tscn              # 新增时间条节点

Global/
  events.gd                      # 新增时间条/腐蚀相关信号
```

### 新文件创建
```
Data/
  Skills/
    merlin_pair_heal.tres        # 对子→元素调和(治疗2)
    merlin_straight_dmg.tres     # 顺子→奥术飞弹(3伤)
    merlin_flush_shield.tres     # 同花→元素护盾(护甲X)

  Cards/
    hearts_k.tres                # ♥K
    hearts_q.tres                # ♥Q (核心：治疗+1)
    hearts_j.tres                # ♥J
    spades_q.tres                # ♠Q
    spades_j.tres                # ♠J
    clubs_q.tres                 # ♣Q
    clubs_k.tres                 # ♣K
    diamonds_j.tres              # ♦J
    diamonds_q.tres              # ♦Q
    diamonds_k.tres              # ♦K
    joker_small.tres             # 小王：阿瓦隆庇护
    joker_big.tres               # 大王：预言显现

  Enemies/
    deep_one.tres                # 深潜者仆从
    fanatic_priest.tres          # 狂信者祭司(精英)
    boss_tentacle.tres           # 千面之魔触须(BOSS)

  Statuses/
    vulnerable.tres              # 易伤（逻辑已硬编码，补.tres）
    strength.tres                # 力量（同上）
    corrosion.tres               # 腐蚀（新状态）
    weak.tres                    # 虚弱

Core/
  Effects/
    apply_corrosion_effect.gd    # 打腐蚀标记效果
    scry_effect.gd               # 预览牌堆效果（大王）
    cancel_buff_effect.gd        # 免疫特殊伤害效果（小王）

Scenes/
  Battle/
    time_bar_ui.tscn             # 时间条UI组件
    time_bar_ui.gd
    victory_screen.tscn          # 结算界面
    victory_screen.gd
```

---

## Phase 1: 数据配置先行（纯 .tres，无代码）

纯 Resource 配置，无代码修改，每项可独立验证。

### Task 1.1: 梅林专属技能配置

**Files:**
- Create: `Data/Skills/merlin_pair_heal.tres`
- Create: `Data/Skills/merlin_straight_dmg.tres`
- Create: `Data/Skills/merlin_flush_shield.tres`
- Note: 单花色技能(♠♥♣♦)复用现有 `single_spade/heart/club/diamond`

- [ ] **Step 1: 创建 merlin_pair_heal.tres**

```gdscript
# 对子→"元素调和"：治疗2点
# Skill 配置
id = "merlin_pair_heal"
skill_name = "元素调和"
description = "对子技能：恢复 2 点生命（弃牌堆→就绪牌堆）。"
pattern_type = 2  # PAIR
target_type = 1   # SELF
effects = [
    ConfiguredEffect {
        effect_script_path = "res://Core/Effects/heal_effect.gd"
        params = {"amount": 2}
    }
]
```

- [ ] **Step 2: 创建 merlin_straight_dmg.tres**

```gdscript
# 顺子→"奥术飞弹"：对单个敌人造成 3 点伤害
id = "merlin_straight_dmg"
skill_name = "奥术飞弹"
description = "顺子技能：对单个敌人造成 3 点伤害。"
pattern_type = 4  # STRAIGHT
target_type = 2   # SINGLE_ENEMY
effects = [
    ConfiguredEffect {
        effect_script_path = "res://Core/Effects/damage_effect.gd"
        params = {"amount": 3}
    }
]
```

- [ ] **Step 3: 创建 merlin_flush_shield.tres**

```gdscript
# 同花→"元素护盾"：获得 X 点护甲
id = "merlin_flush_shield"
skill_name = "元素护盾"
description = "同花技能：获得 4 点护甲。"
pattern_type = 5  # FLUSH
target_type = 1   # SELF
effects = [
    ConfiguredEffect {
        effect_script_path = "res://Core/Effects/block_effect.gd"
        params = {"amount": 4}
    }
]
```

- [ ] **Step 4: 更新 SkillResolver 载入梅林技能**

修改 `Core/Resolver/skill_resolver.gd`，将对子/顺子/同花指向梅林专属技能。方式是新增 `_merlin_skill_database` 字典，通过检查某个 flag 或配置文件决定加载哪套。Demo 0.95 直接硬替换：

```
// 修改 _skill_database 中的 PAIR / STRAIGHT / FLUSH 路径
const SKILL_PAIR_SCRIPT := preload("res://Data/Skills/merlin_pair_heal.tres")
const SKILL_STRAIGHT_SCRIPT := preload("res://Data/Skills/merlin_straight_dmg.tres")
const SKILL_FLUSH_SCRIPT := preload("res://Data/Skills/merlin_flush_shield.tres")
```

其他（三条/葫芦/四条）保留通用伤害技能，也可新增。

- [ ] **Step 5: 验证**

启动战斗，测试：
- 出对子 → 触发"元素调和"，弃牌堆2张回就绪牌堆
- 出顺子(3张) → 触发"奥术飞弹"，敌人-3HP
- 出同花(5张) → 触发"元素护盾"，护甲+4

---

### Task 1.2: 特殊卡牌配置（J/Q/K + 双王）

**Files:**
- Create: `Data/Cards/hearts_k.tres`
- Create: `Data/Cards/hearts_q.tres`
- Create: `Data/Cards/hearts_j.tres`
- Create: `Data/Cards/spades_q.tres`
- Create: `Data/Cards/spades_j.tres`
- Create: `Data/Cards/clubs_q.tres`
- Create: `Data/Cards/clubs_k.tres`
- Create: `Data/Cards/diamonds_j.tres`
- Create: `Data/Cards/diamonds_q.tres`
- Create: `Data/Cards/diamonds_k.tres`
- Create: `Data/Cards/joker_small.tres`
- Create: `Data/Cards/joker_big.tres`

- [ ] **Step 1: 创建 ♥Q（核心治疗增强牌）**

```gdscript
# ♥Q — 持有型，牌库中时治疗效果+1
id = "hearts_q"
suit = HEART(1)
rank = 12
card_type = PASSIVE_HOLD(1)
display_name = "♥Q"
description = "持有型：当这张牌处于你的牌库时，你受到的治疗效果额外增加一点。"
special = CardSpecialData {
    hold_sequence = EffectSequence {
        effects = [
            ConfiguredEffect {
                effect_script_path = "res://Core/Effects/apply_status_effect.gd"
                params = {"status_id": "strength", "stacks": 1}  # 或用新状态 "enhanced_heal"
            }
        ]
    }
}
```

**设计决策：** 治疗+1效果可以通过施加一个自定义状态实现，或在 BattleAPI.heal() 中检查牌库是否有 ♥Q。推荐用状态方案更统一。如果暂时没有"增强治疗"状态，先简化为 BattleAPI 中检查牌库的硬编码逻辑——但 Demo 1.0 前应数据驱动化。

- [ ] **Step 2: 创建 ♠K（主动型，沿用已有模式）**

参考已有 `spades_k.tres` 模式创建。

- [ ] **Step 3: 创建其他 J/Q/K（各具特色）**

每张牌至少一种行为（持有/被动/主动）。推荐分配：

| 卡牌 | 类型 | 效果 |
|------|------|------|
| ♠J | 被动型 | 当用于攻击牌型时，伤害+1 |
| ♠Q | 持有型 | 牌库中时，抽牌阶段多抽1张 |
| ♥J | 被动型 | 当用于治疗牌型时，治疗量+1 |
| ♥K | 主动型 | 单张打出→回复3点（替代默认1点） |
| ♣J | 被动型 | ✅ 已有（额外6伤） |
| ♣Q | 持有型 | 牌库中时，获得护甲时额外+1 |
| ♣K | 主动型 | 单张打出→削甲3点（替代默认1点） |
| ♦J | 被动型 | 当用于护甲牌型时，护甲+1 |
| ♦Q | 持有型 | 牌库中时，每回合自动获得1护甲 |
| ♦K | 主动型 | 单张打出→获得5护甲（替代默认2点） |

> 如果工作量过大，优先保证：♥Q（治疗核心）、双王（梅林标志）、及每花色至少1张J或K。

- [ ] **Step 4: 创建 小王——"阿瓦隆庇护"**

```gdscript
# 小王 — 主动型，单张打出→获得一层"护盾"状态，免疫下一次特殊伤害
id = "joker_small"
suit = SPADE(0)  # 或独立花色
rank = 14?  # 特殊值
card_type = JOKER(4)
display_name = "🃏 小王"
```

新效果：`cancel_buff_effect.gd` → 施加"庇护"状态（时长1回合，免疫下次特殊伤害）。效果代码在 Phase 5 实现，Step 4 只创建 .tres 占位。

- [ ] **Step 5: 创建 大王——"预言显现"**

```gdscript
# 大王 — 主动型，单张打出→预览牌堆顶3张并按任意顺序放回
id = "joker_big"
# ...类似结构，效果引用 scry_effect.gd（Phase 5实现）
```

- [ ] **Step 6: 验证牌库加载**

启动战斗，检查 `DeckFactory` 是否成功加载所有14张特殊牌，牌库总数为 40+14=54 张。

---

### Task 1.3: 敌人数据配置

**Files:**
- Create: `Data/Enemies/deep_one.tres`
- Create: `Data/Enemies/fanatic_priest.tres`
- Create: `Data/Enemies/boss_tentacle.tres`
- Modify: `CustomResources/enemy_data.gd`（扩展时间条、特殊技能字段）

- [ ] **Step 1: 扩展 EnemyData**

在 `CustomResources/enemy_data.gd` 新增字段：

```gdscript
@export_group("Time Bar")
@export var has_time_bar: bool = false
@export var time_bar_growth_per_turn: float = 0.0  # 每回合增长百分比 0.0~1.0
@export var time_bar_max: float = 1.0
@export var time_bar_skill_damage: int = 0
@export var time_bar_skill_description: String = ""

@export_group("Phase Transition")
@export var has_phase_two: bool = false
@export var phase_two_hp_threshold: float = 0.5  # 50% HP 进入二阶段
@export var phase_two_time_bar_growth: float = 0.0

@export_group("Special Abilities")
@export var applies_corrosion: bool = false
@export var corrosion_interval: int = 0  # 每N回合施加一次
@export var corrosion_amount: int = 1

@export_group("Multi-enemy")
@export var is_summoner: bool = false
```

- [ ] **Step 2: 创建 deep_one.tres（深潜者仆从）**

```gdscript
id = "deep_one"
enemy_name = "深潜者仆从"
max_hp = 12
base_damage = 3
ai_attack_weight = 4
ai_defend_weight = 1
applies_corrosion = true
corrosion_interval = 3
corrosion_amount = 1
```

- [ ] **Step 3: 创建 fanatic_priest.tres（狂信者祭司·精英）**

```gdscript
id = "fanatic_priest"
enemy_name = "狂信者祭司"
max_hp = 30
base_damage = 2
ai_attack_weight = 3
ai_defend_weight = 2
has_time_bar = true
time_bar_growth_per_turn = 0.25  # 每回合25%
time_bar_skill_damage = 5
time_bar_skill_description = "亵渎咏唱：造成5点特殊伤害并施加腐蚀"
```

- [ ] **Step 4: 创建 boss_tentacle.tres（千面之魔触须·BOSS）**

```gdscript
id = "boss_tentacle"
enemy_name = "千面之魔的触须"
max_hp = 50
base_damage = 3
ai_attack_weight = 5
ai_defend_weight = 0
has_time_bar = false  # 阶段一没有
has_phase_two = true
phase_two_hp_threshold = 0.5
phase_two_time_bar_growth = 0.5  # 阶段二每回合50%
applies_corrosion = true
corrosion_interval = 2
corrosion_amount = 2
```

- [ ] **Step 5: 验证加载**

确保 `load("res://Data/Enemies/xxx.tres")` 无误，数据字段可读。

---

### Task 1.4: 状态数据配置

**Files:**
- Create: `Data/Statuses/vulnerable.tres`
- Create: `Data/Statuses/strength.tres`
- Create: `Data/Statuses/corrosion.tres`
- Create: `Data/Statuses/weak.tres`

- [ ] **Step 1: 创建 vulnerable.tres（易伤）**

```gdscript
id = "vulnerable"
status_name = "易伤"
description = "受到的所有伤害提高50%。"
max_stacks = 1
default_duration = 2  # 持续2回合
stack_behavior = REFRESH(0)
triggers = []  # 无触发器——数值修正已在 damage_effect 硬编码
```

注意：当前 `damage_effect.gd` 已硬编码 vulnerable 检查逻辑（`get_status_stacks("vulnerable")`），配置此 .tres 后即可在编辑器中给敌人配置"易伤"能力。

- [ ] **Step 2: 创建 strength.tres（力量）**

```gdscript
id = "strength"
status_name = "力量"
description = "造成的伤害+1/层。"
max_stacks = 10
default_duration = 0  # 永久（战斗内）
stack_behavior = STACK(1)
triggers = []
```

同样，`damage_effect.gd` 已硬编码力量修正。

- [ ] **Step 3: 创建 corrosion.tres（腐蚀——框架）**

```gdscript
id = "corrosion"
status_name = "腐蚀"
description = "受到影响的手牌被标记。抽到腐蚀牌时额外弃1张；用于组成牌型时该牌型技能效果减半。"
max_stacks = 1
default_duration = 0  # 需净化才移除
stack_behavior = REFRESH(0)
triggers = []  # 不在StatusComponent触发，在卡牌层面触发
```

注意：腐蚀与普通状态不同——它标记的是**卡牌**而非角色，触发时机在"抽牌"和"打牌"时。这需要新建效果类来处理，Phase 4 实现。

- [ ] **Step 4（可选）：创建 weak.tres（虚弱）**

```gdscript
id = "weak"
status_name = "虚弱"
description = "造成的伤害降低25%。"
max_stacks = 1
default_duration = 2
stack_behavior = REFRESH(0)
# 需要扩展 damage_effect 加入 weak 检查
```

- [ ] **Step 5: 验证**

在场景中挂载 StatusComponent，施加易伤/力量状态，观察伤害数值修正是否正确（检查已有 damage_effect 逻辑）。

---

## Phase 2: 战斗系统增强（多敌人 + 敌方AI）

### Task 2.1: 多敌人战斗布局

**Files:**
- Modify: `Battle/battle.tscn` — 支持多个 Enemies
- Modify: `Battle/battle_controller.gd` — 管理多个敌人
- Modify: `Battle/enemy_controller.gd` — 支持多个实例
- Modify: `Battle/enemy.tscn` — 保持可复用
- Modify: `Scenes/UI/enemy_hud.tscn` — 多敌人 HUD

- [ ] **Step 1: 分析当前单敌人结构**

当前 `battle.tscn`：
```
Battle (BattleController)
  BattlefieldLayer
    Background
    PlayerCharacter
    EffectsContainer
    Enemy (instance Enemy.tscn)
      EnemyUI (在Enemy.tscn内)
      EnemyController (在 Enemy 子节点)
  PlayerHUD
  EnemyHUD
  SystemHUD
  Log
  TurnManager
  PlayerController
```

- [ ] **Step 2: 改为多敌人容器**

```gdscript
# BattlefieldLayer 下新增 EnemyContainer 节点
BattlefieldLayer
  EnemyContainer  # Node2D
    Enemy_1 (instance Enemy.tscn)
    Enemy_2 (instance Enemy.tscn)
    Enemy_3 (instance Enemy.tscn, optional for boss only)
```

- [ ] **Step 3: 修改 BattleController 管理多敌人**

```gdscript
# 新增
var enemy_controllers: Array[EnemyController] = []
var enemy_nodes: Array[Node] = []

func _init_enemies(enemy_data_list: Array[EnemyData]) -> void:
    var container = $BattlefieldLayer/EnemyContainer
    for i in range(enemy_data_list.size()):
        var data = enemy_data_list[i]
        var enemy_instance = ENEMY_SCENE.instantiate()
        container.add_child(enemy_instance)
        enemy_nodes.append(enemy_instance)
        
        # 初始化组件
        var el = ENEMY_LIFE_SCRIPT.new()
        el.name = "LifeComponent"
        el.max_hp = data.max_hp
        enemy_instance.add_child(el)
        
        var eb = BLOCK_COMPONENT_SCRIPT.new()
        eb.name = "BlockComponent"
        enemy_instance.add_child(eb)
        
        var ec = enemy_instance.get_node("EnemyController")
        ec.setup(data, i)  # 传入索引
        enemy_controllers.append(ec)
```

- [ ] **Step 4: 修改技能目标解析——多敌人支持**

当前 `SkillResolver._resolve_targets()` 只支持 `single_enemy` 和 `all_enemies`。多敌人场景中：
- `single_enemy` → 选择其中一个
- `all_enemies` → 作用于所有敌人（当前已有逻辑但需确保 `enemy_targets` 传递正确）

修改 `HandCardComponent._pick_cards` / SkillToken targeting 以支持多敌人中选一个。

- [ ] **Step 5: EnemyUI 位置布局**

根据敌人数量自动排列位置：
- 1个：居中（x=1046）
- 2个：x=850, x=1242
- 3个：x=700, x=1046, x=1392

在 EnemyController.setup() 或 BattleController 中设置 position。

- [ ] **Step 6: 验证**

启动战斗，传入2个村民数据，确认：
- 两个敌人都出现在场上
- 点击选中其中一个
- 技能施放到目标敌人
- 敌人死亡不影响另一个

---

### Task 2.2: 时间条机制

**Files:**
- Create: `Scenes/Battle/time_bar_ui.gd`
- Create: `Scenes/Battle/time_bar_ui.tscn`
- Modify: `Battle/enemy_controller.gd` — 时间条逻辑
- Modify: `Global/events.gd` — 新增时间条信号

- [ ] **Step 1: 新增信号**

在 `events.gd` 新增：

```gdscript
signal time_bar_changed(enemy_index: int, progress: float)  # 0.0 ~ 1.0
signal time_bar_triggered(enemy_index: int)
```

- [ ] **Step 2: 实现时间条UI**

`time_bar_ui.tscn` 设计：
- ProgressBar 或 ColorRect
- 显示在敌人头顶
- 增长动画
- 满时闪烁/变红提示

```gdscript
# time_bar_ui.gd
class_name TimeBarUI
extends ProgressBar

func setup(max_value: float = 1.0) -> void:
    max_value = max_value
    value = 0.0
    visible = false

func set_progress(progress: float) -> void:
    value = progress
    visible = progress > 0.0
```

- [ ] **Step 3: 扩展 EnemyController 管理时间条**

```gdscript
# EnemyController 新增
var _time_bar_progress: float = 0.0

func _process_time_bar(context: Dictionary) -> void:
    if not _data.has_time_bar:
        return
    _time_bar_progress += _data.time_bar_growth_per_turn
    Events.time_bar_changed.emit(_enemy_index, _time_bar_progress)
    
    if _time_bar_progress >= 1.0:
        _time_bar_progress = 0.0
        _trigger_time_bar_skill()

func _trigger_time_bar_skill() -> void:
    # 对玩家造成特殊伤害（走 BattleAPI.player_take_damage_async）
    # 同时施加腐蚀
    Events.time_bar_triggered.emit(_enemy_index)
    Events.append_battle_log("时间条触发：%s" % _data.time_bar_skill_description)
    await BattleAPI.player_take_damage_async("time_bar", _data.time_bar_skill_damage)
```

- [ ] **Step 4: BattleController 连接时间条信号 → UI**

战场 UI 监听 `time_bar_changed`，更新对应敌人的时间条进度条。

- [ ] **Step 5: 精英战伤害减少时间条**

玩家对精英造成伤害时，按比例减少时间条进度。在 `BattleController` 或 `Events.damage_dealt` 回调中：

```gdscript
# 每10点伤害减少25%时间条
func _on_damage_dealt(source: String, target: String, amount: int, final_amount: int) -> void:
    if target == "fanatic_priest" or target.begins_with("Enemy"):
        # 找到对应enemy controller减少时间条
        var reduction = floor(final_amount / 10.0) * 0.25
        _reduce_time_bar(enemy_index, reduction)
```

- [ ] **Step 6: 验证**

配置祭司精英战，验证：
- 回合开始时时间条增长
- UI 进度条实时更新
- 满100%触发特殊伤害弹窗
- 玩家打伤害减少时间条

---

### Task 2.3: 敌方AI增强——腐蚀施加

**Files:**
- Modify: `Battle/enemy_controller.gd` — 腐蚀施加逻辑
- Modify: `Battle/ai/simple_weight_ai.gd` — 可选扩展

- [ ] **Step 1: 在 EnemyController 中添加腐蚀施加入口**

```gdscript
func _apply_corrosion_to_player(count: int = 1) -> void:
    if not _data.applies_corrosion:
        return
    Events.append_battle_log("%s 施加了腐蚀！" % _data.enemy_name)
    # 随机标记玩家手牌中的 count 张牌
    # 此功能在 Phase 4 实现后才有实质效果，先留接口
    var hand = _get_player_hand()
    if hand.size() >= count:
        _mark_cards(hand, count)
```

- [ ] **Step 2: 集成到 AI 决策**

在回合执行动作中，按回合间隔触发：

```gdscript
func _start_enemy_action() -> void:
    # ... 现有逻辑
    if _data.applies_corrosion and _enemy_turn_index > 0:
        if _enemy_turn_index % _data.corrosion_interval == 0:
            _apply_corrosion_to_player(_data.corrosion_amount)
            return  # 腐蚀回合只做腐蚀，不攻击（或攻击+腐蚀两阶段）
    
    # 现有攻击/防御逻辑...
```

- [ ] **Step 3: 验证**

战斗日志出现"深潜者仆从 施加了腐蚀！"，且手牌中的牌被标记（UI标记待Phase 4）。

---

## Phase 3: 多敌人协同 & 精英体验

### Task 3.1: 简易二对一战斗（村民+深潜者）

**Files:**
- Modify: `Battle/battle_controller.gd` — 多敌人初始化

- [ ] **Step 1: 修改 BattleController.start_battle()**

```gdscript
# 支持传敌人列表
func start_battle(enemy_data_list: Array[EnemyData] = []) -> void:
    if enemy_data_list.is_empty():
        # 默认测试：村民+深潜者
        enemy_data_list = [
            load("res://Data/Enemies/villager.tres"),
            load("res://Data/Enemies/deep_one.tres"),
        ]
    _init_enemies(enemy_data_list)
    # ... 其余逻辑
```

- [ ] **Step 2: 验证**

两个敌人同时上场，各自独立行动：
- 村民每回合攻击2点
- 深潜者每3回合施腐蚀+攻击
- 击败一个后另一个继续战斗
- 全部击败 → 胜利

---

### Task 3.2: 精英战体验（狂信者祭司）

**Files:**
- Modify: `Battle/battle_controller.gd` — 时间条UI初始化

- [ ] **Step 1: 配置祭司单挑战**

祭司作为单个精英上场：
- HP 30
- 每回合攻击2 + 时间条+25%
- 时间条满 → 5特殊伤害 + 施加腐蚀
- 每10点伤害减少25%时间条

- [ ] **Step 2: 添加玩家伤害减少时间条**

```gdscript
# BattleController 监听 damage_dealt
func _on_damage_dealt(source: String, target: String, amount: int, final_amount: int) -> void:
    # 查找对应enemy_index
    var enemy_idx = _find_enemy_index_by_name(target)
    if enemy_idx >= 0 and enemy_controllers[enemy_idx]._data.has_time_bar:
        var reduction = floor(final_amount / 10.0) * 0.25
        enemy_controllers[enemy_idx].reduce_time_bar(reduction)
```

- [ ] **Step 3: 验证精英战**

玩家需在时间条满前集中输出，体验紧急感与资源管理。

---

## Phase 4: 腐蚀系统实现

### Task 4.1: 卡牌腐蚀标记数据结构

**Files:**
- Modify: `CustomResources/card_data.gd` — 新增腐蚀标记字段
- Modify: `Global/events.gd` — 新增腐蚀相关信号

- [ ] **Step 1: 扩展 CardData**

```gdscript
# 新增
@export var is_corrupted: bool = false
# 或运行时标记（推荐）
var corrupted: bool = false
```

由于 CardData 是 Resource，运行时修改不会持久化到文件。建议用场景中的包装节点或字典记录腐蚀状态。更简单的方式：

```gdscript
# 在 DeckManager 或全局维护一个 corrupted_card_ids: Dictionary
# 或在 CardData 上加 transient 运行时变量
# Godot 4.x 允许 Resource 运行时属性，但需注意不复位
```

推荐方案：**在 DeckManager 中维护一个 `corrupted_card_ids: Dictionary = {}`**，以 card.id 为 key。卡牌转移牌堆时状态保留（用同一份 CardData 实例）。

```gdscript
# DeckManager 新增
var corrupted_card_ids: Dictionary = {}  # id -> true

func mark_corrupted(card: CardData) -> void:
    corrupted_card_ids[card.id] = true
    Events.corruption_marked.emit(card)

func is_corrupted(card: CardData) -> bool:
    return corrupted_card_ids.has(card.id)

func cleanse_corruption(card: CardData) -> void:
    corrupted_card_ids.erase(card.id)
    Events.corruption_cleansed.emit(card)
```

- [ ] **Step 2: 新增信号**

```gdscript
# events.gd
signal corruption_marked(card)
signal corruption_cleansed(card)
signal corrupted_card_drawn(card)
signal corrupted_card_played_in_pattern(card)
```

- [ ] **Step 3: 验证**

标记一张牌为腐蚀，检查 DeckManager 中状态正确。

---

### Task 4.2: 腐蚀惩罚效果

**Files:**
- Create: `Core/Effects/corruption_draw_penalty.gd`
- Create: `Core/Effects/corruption_pattern_penalty.gd`

- [ ] **Step 1: 抽到腐蚀牌惩罚**

当抽到腐蚀牌时（在 PlayerController.draw_cards 或 DeckManager.draw_card 中检测）：

```gdscript
# corruption_draw_penalty.gd
# 抽到腐蚀牌时，额外从手牌弃1张
func execute(context: Dictionary) -> void:
    var hand = context.get("hand_manager")
    var deck = context.get("deck_manager")
    if hand.get_card_count() > 0:
        # 强制弃最右边一张（或随机弃）
        var cards = hand.get_cards()
        var to_discard = cards.back()
        hand.remove_card(to_discard)
        deck.discard_card(to_discard, "corruption_penalty")
    Events.append_battle_log("腐蚀惩罚：抽到腐蚀牌，额外弃1张！")
```

在 `PlayerController._on_phase_changed` 的 DRAW 阶段，抽牌后检查手牌是否有腐蚀牌：

```gdscript
func _check_corruption_penalty() -> void:
    for card in hand_manager.get_cards():
        if deck_manager.is_corrupted(card):
            Events.corrupted_card_drawn.emit(card)
            # 压入惩罚效果到 EffectStack
            var penalty = CORRUPTION_DRAW_SCRIPT.new()
            penalty.setup({"source": "corruption"})
            skill_resolver.effect_stack.push(penalty, {
                "hand_manager": hand_manager,
                "deck_manager": deck_manager,
            })
    skill_resolver.effect_stack.resolve_all()
```

- [ ] **Step 2: 用作牌型惩罚**

当腐蚀牌被用于组成非单张牌型时，该牌型技能效果减半：

```gdscript
# corruption_pattern_penalty.gd
# 在 SkillResolver.resolve_played_cards() 中检查
# 如果 cards 中有腐蚀牌，对所有 damage_effect 的 amount 减半

func _has_corrupted_cards(cards: Array, deck_manager) -> bool:
    for card in cards:
        if deck_manager.is_corrupted(card):
            return true
    return false

# 修改 resolve_played_cards 中的 _calc_total_damage
# 或更简单：在 effects 遍历时动态减半
```

更优雅的实现：在 `SkillResolver.resolve_played_cards()` 中，构建 effect_context 时加入 `"corruption_penalty": true`，然后在 `DamageEffect.execute()` 中检查 `context.get("corruption_penalty", false)` 并减半。

- [ ] **Step 3: 验证**

- 抽到有腐蚀标记的牌→触发额外弃牌
- 用腐蚀牌组顺子→顺子伤害减半（3→1.5→1）
- 净化后恢复正常

---

### Task 4.3: 腐蚀UI反馈

**Files:**
- Modify: `Scenes/CardUI/card_ui.gd` — 腐蚀视觉效果

- [ ] **Step 1: CardUI 显示腐蚀标记**

```gdscript
# card_ui.gd 新增
func set_corrupted(value: bool) -> void:
    if value:
        # 添加绿色/紫色覆盖层
        panel.self_modulate = Color(0.5, 0.0, 0.5, 0.3)  # 紫色半透明
        title.add_theme_color_override("font_color", Color.PURPLE)
    else:
        panel.self_modulate = Color(1, 1, 1, 1)
        title.remove_theme_color_override("font_color")
```

在 HandUI 渲染手牌时检查腐蚀状态并设置。

- [ ] **Step 2: 验证**

被腐蚀的卡牌在手中显示为紫色标记。

---

### Task 4.4: 净化机制

利用现有的 ChoiceService 实现净化——玩家可以在自己回合中净化手牌中的腐蚀牌。简化为：♦单张技能改为"净化"（削甲→净化当前选中牌），或单设净化按钮。

**简化方案（Demo0.95）：** 在出牌阶段新增"净化"按钮，消耗1张手牌清除1张腐蚀。

- [ ] **Step 1: 在 PlayerHUD 添加净化按钮或效果**

或者更简单：腐蚀效果只持续到回合结束（简化duration=1），自动清除。

决定：Demo 0.95 采用**限时腐蚀**——腐蚀牌在本回合结束时自动净化（体现"临时侵蚀"概念）。完整净化系统留给1.0。

这样 Task 4.4 简化为：在 `TurnManager` 的回合结束阶段，遍历所有牌堆清除腐蚀标记。

```gdscript
# DeckManager 新增
func cleanse_all_corruption() -> void:
    corrupted_card_ids.clear()
    Events.append_battle_log("回合结束：所有腐蚀标记已净化")
```

---

## Phase 5: BOSS战 & 结算

### Task 5.1: BOSS二阶段机制

**Files:**
- Modify: `Battle/enemy_controller.gd` — 二阶段切换
- Modify: `Battle/battle_controller.gd` — 二阶段事件广播

- [ ] **Step 1: EnemyController 监控HP**

```gdscript
func _on_life_component_hp_changed(current: int, max_hp: int) -> void:
    if not _data.has_phase_two:
        return
    if _phase_two_activated:
        return
    if float(current) / float(max_hp) <= _data.phase_two_hp_threshold:
        _activate_phase_two()

func _activate_phase_two() -> void:
    _phase_two_activated = true
    Events.append_battle_log("%s 进入了第二阶段！" % _data.enemy_name)
    # 改变行为参数：增加时间条增长、切换AI权重、广播事件
    if _data.phase_two_time_bar_growth > 0:
        _data.time_bar_growth_per_turn = _data.phase_two_time_bar_growth  # 运行时修改副本
    
    # 触发BOSS台词
    Events.battle_over_screen_requested.emit("痛苦……更多……混乱！", 0)  # 临时显示文本
```

- [ ] **Step 2: 二阶段行为变更**

BOSS在二阶段：
- 时间条变为每回合+50%
- 每3回合释放"精神震爆"（伤害=玩家手牌数）
- 所有伤害提高30%（根据设计文档中的"弱点暴露"——改为BOSS受伤+30%）

```gdscript
func _trigger_phase_two_skills() -> void:
    if _enemy_turn_index % 3 == 0:  # 每3回合
        var hand_count = _get_player_hand_count()
        Events.append_battle_log("精神震爆：造成 %d 点特殊伤害！" % hand_count)
        await BattleAPI.player_take_damage_async("mind_blast", hand_count)
```

- [ ] **Step 3: 验证**

BOSS HP降至50%以下时，触发二阶段：
- 时间条增速变快
- 出现精神震爆技能
- 攻击频率增加

---

### Task 5.2: 结算界面（基础版）

**Files:**
- Create: `Scenes/Battle/victory_screen.tscn`
- Create: `Scenes/Battle/victory_screen.gd`
- Modify: `Battle/battle_controller.gd` — 触发结算

- [ ] **Step 1: 创建结算界面场景**

简易结算面板包含：
- 胜利/失败标题
- 本局统计数据：回合数、承受伤害、销毁牌数、最终牌库数
- "继续"按钮（回到主场景或关闭）

```gdscript
# victory_screen.gd
class_name VictoryScreen
extends CanvasLayer

@onready var title_label: Label = $Panel/Title
@onready var stats_label: Label = $Panel/Stats
@onready var continue_button: Button = $Panel/ContinueButton

var stats: Dictionary = {}

func show_result(type: String, data: Dictionary = {}) -> void:
    title_label.text = "Victorious!" if type == "win" else "Game Over!"
    stats = data
    stats_label.text = _format_stats(data)
    visible = true

func _format_stats(data: Dictionary) -> String:
    return "回合: %d\n承受伤害: %d\n销毁卡牌: %d\n最终牌库: %d张" % [
        data.get("turns", 0),
        data.get("total_damage_taken", 0),
        data.get("cards_destroyed", 0),
        data.get("final_deck_size", 0),
    ]
```

- [ ] **Step 2: BattleController 收集统计并显示**

```gdscript
var battle_stats: Dictionary = {
    "turns": 0,
    "total_damage_taken": 0,
    "cards_destroyed": 0,
    "final_deck_size": 0,
}

func _on_battle_over_screen_requested(text: String, type) -> void:
    # 收集最终数据
    battle_stats.turns = turn_manager.turn_number
    battle_stats.final_deck_size = player_controller.deck_manager.draw_pile.size()
    battle_stats.cards_destroyed = player_controller.deck_manager.destroyed_pile.size()
    
    # 显示结算
    var vc = VICTORY_SCREEN.instantiate()
    add_child(vc)
    vc.show_result("win" if type == 0 else "lose", battle_stats)
```

- [ ] **Step 3: 数据追踪**

在 BattleAPI/Events 中追踪承受伤害总量：

```gdscript
# BattleAPI 中
var total_damage_taken: int = 0

func deal_damage(...) -> int:
    # ... 现有逻辑
    if target_node == _player_controller:
        total_damage_taken += remaining
    # ...
```

- [ ] **Step 4: 验证**

击败BOSS后显示结算界面，数据准确。

---

### Task 5.3: 大王/小王专属效果实现

**Files:**
- Create: `Core/Effects/scry_effect.gd` — 预览/排序牌堆
- Create: `Core/Effects/shield_effect.gd` — 免疫特殊伤害护盾
- Create: `Core/Effects/enhanced_heal_effect.gd` — ♥Q治疗增强（可选）

- [ ] **Step 1: ScryEffect——大王"预言显现"**

```gdscript
# scry_effect.gd
# 展示就绪牌堆顶 N 张牌，让玩家按任意顺序放回
class_name ScryEffect
extends BaseEffect

func execute(context: Dictionary) -> void:
    var amount: int = int(params.get("amount", 3))
    var deck_manager = _get_deck_manager(context)
    if deck_manager == null:
        return
    
    # 取出顶部N张
    var top_cards: Array = []
    for i in range(mini(amount, deck_manager.draw_pile.size())):
        top_cards.append(deck_manager.draw_pile.pop_front())
    
    # 用ChoiceService展示并让玩家选顺序
    # 简化：展示为可排序列表
    var options: Array = []
    for card in top_cards:
        options.append({
            "id": card.id,
            "label": card.get_short_text(),
            "enabled": true,
            "payload": card,
        })
    
    # ChoiceService 多选+排序模式（需要扩展ChoiceService支持排序）
    # 简易替代：直接按原序放回
    for card in top_cards:
        deck_manager.draw_pile.push_front(card)
    
    Events.append_battle_log("大王：预言显现（预览3张）")
```

**简化方案：** 先只显示牌堆顶3张的文本信息（通过 ChoiceOverlay 弹窗展示），然后按原序放回。真正的重排序留给 Demo 1.0。

- [ ] **Step 2: ShieldEffect——小王"阿瓦隆庇护"**

```gdscript
# shield_effect.gd
# 获得一层"庇护"状态，免疫下一次特殊伤害
class_name ShieldEffect
extends BaseEffect

func execute(context: Dictionary) -> void:
    var player = context.get("player_controller")
    if player == null:
        return
    # 施加"庇护"状态（持续到被消耗或回合结束）
    var status_component = player.get_node_or_null("StatusComponent")
    if status_component:
        var shield_data = preload("res://Data/Statuses/divine_shield.tres")
        status_component.apply_status(shield_data, 1)
    Events.append_battle_log("小王：阿瓦隆庇护已激活！")
```

- [ ] **Step 3: 创建 divine_shield.tres 状态**

简单配置：1层，1回合，存储为新的状态数据。

- [ ] **Step 4: 验证双王牌**

牌库中包含双王，成功打出并触发效果。

---

### Task 5.4: ♥Q 治疗增强

- [ ] **Step 1: 方案A（推荐）——BattleAPI 检查牌库**

```gdscript
# BattleAPI.heal() 中
func heal(amount: int, context: Dictionary = {}) -> int:
    # 检查牌库中是否有 ♥Q
    var deck_manager = _deck_manager
    if deck_manager:
        var has_heart_q = false
        for card in deck_manager.draw_pile:
            if card.id == "hearts_q":
                has_heart_q = true
                break
        if not has_heart_q:
            for card in deck_manager.discard_pile:
                if card.id == "hearts_q":
                    has_heart_q = true
                    break
        if has_heart_q:
            amount += 1  # 治疗量+1
            Events.append_battle_log("♥Q 效果：治疗量+1")
    # 原有逻辑...
```

- [ ] **Step 2: 验证**

弃牌堆有♥Q时，打出红桃技能治疗2（而非1）。

---

## Phase 6: 集成测试 & 整合

### Task 6.1: BOSS战完整流程测试

- [ ] **Step 1: 配置完整BOSS战**

修改 `battle_controller.gd` 的 `start_battle()`，传入 boss_tentacle 作为唯一敌人。

```
start_battle([load("res://Data/Enemies/boss_tentacle.tres")])
```

- [ ] **Step 2: 端到端通关测试**

手动测试完整流程：
1. 54张牌库（40基础 + 12JQK + 2Joker）
2. 梅林专属技能（对子=治疗，顺子=伤害，同花=护盾）
3. BOSS 50HP，阶段一正常攻击+腐蚀
4. 打到25HP触发二阶段，时间条加速+精神震爆
5. 击败BOSS → 结算界面

- [ ] **Step 3: edge case 测试**

- 牌库抽空→抽牌失败→触发 defeat
- 腐蚀多张手牌
- 时间条多次触发
- 单花色技能全部打出
- 大王/小王效果

- [ ] **Step 4: LSP 检查所有新文件**

```bash
# Godot 脚本诊断
检查所有新 .gd 文件无语法错误、无类型警告
```

---

## 总体工作量估算

| 阶段 | 任务数 | 新 .gd | 新 .tres | 修改文件 | 估算工时 |
|------|--------|--------|----------|----------|----------|
| P1 数据配置 | 4 tasks | 0 | ~25 | 2 | 2-3天 |
| P2 战斗增强 | 3 tasks | 2 | 0 | 5 | 2-3天 |
| P3 精英体验 | 2 tasks | 0 | 0 | 2 | 1天 |
| P4 腐蚀系统 | 4 tasks | 3 | 0 | 4 | 2天 |
| P5 BOSS+结算 | 4 tasks | 5 | 2 | 3 | 2-3天 |
| P6 集成测试 | 1 task | 0 | 0 | 1 | 1天 |

**总计：~18 个任务，10-15天（按独立工作日估算）**
**依赖关系：** P1 → P2 → P3 → P4 → P5 → P6（严格串行）

---

## 设计决策记录

| ID | 决策 | 理由 |
|----|------|------|
| D1 | 腐蚀状态标记存在 DeckManager 的字典中，而非卡牌Resource上 | Resource 实例可能被复制，字典管理生命周期更可控 |
| D2 | 战斗暂时单敌人/Boss为主，多敌人框架预留但不深入 | 避免架构膨胀，保持 Demo 0.95 范围可控 |
| D3 | 时间条作为 EnemyData 属性而非独立系统 | 精英专属机制，不需要通用化 |
| D4 | 腐蚀效果简化为"回合结束自动净化" | 避免复杂净化交互，Demo 1.0 再深化 |
| D5 | 大王"预言显现"先做只展示不放回排序 | 重排序需要扩展 ChoiceService，时间成本高 |
| D6 | ♥Q 增强用硬编码检查牌库 | 数据驱动化留给1.0，避免为新状态额外工作 |
