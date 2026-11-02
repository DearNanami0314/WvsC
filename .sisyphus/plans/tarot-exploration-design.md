# 塔罗牌驱动的探索推进 — 设计方案 v2

> **项目**：WvsC（法师大战克苏鲁）
> **类型**：架构演进设计文档
> **作者**：Sisyphus
> **日期**：2026-08-12
> **状态**：v2 (含自评修订 + 用户拍板) — 待用户最终确认 → 实施
> **范围**：周目流程从"扁平节点串"演进为"塔罗牌组驱动的多关卡节点图"
> **v1→v2 关键变更**：
> - D6 EffectStack.resolve_all 升级为协程并 await effect.execute
> - D7 RunState 引入 enum Phase，废弃空串语义判断
> - D8 存档 schema 引入 save_version 字段，旧版不兼容即删
> - D9 RunConfig.nodes 字段废弃，运行时不参与查询
> - D10 翻牌动画由 Events 信号驱动，RunManager 不 await UI 节点
> - Q-A2/B1/C1/D2-3 用户拍板：关末牌自定 / 动画后自动进节点 / choose_one_of_three 阻塞 / 周目级 special_tarot_pool（移除式）
> - Phase 拆分重排：新增 P1.5 EffectStack 异步化回归测试

---

## 1. 背景与动机

### 1.1 现状
当前 `RunConfig.nodes: Array[ExploreNodeBase]` 是扁平节点数组，节点之间靠 `next_node_id: String` 字符串寻路。周目实例硬编码在 `RunManager._build_test_run_config()`（约 113 行代码手工构造 10 个节点）。

问题：
- **不支持多关**：一关只对应一个无分支线性流程，无法表达"剧本 ⊆ 关 ⊆ 幕"的设计
- **周目实例不可数据化**：新增周目要改源码，无法在编辑器里建 `.tres`
- **缺乏仪式感**：节点间没有视觉载体，玩家没有"翻牌推进"的体验

### 1.2 演进目标
引入"塔罗牌"作为"一关的节点入口容器"：
- **一关 = 一副塔罗牌组**，关卡内推进 = 逐张翻牌
- **一张塔罗牌绑定一个或一组探索节点**（组内节点链靠 `next_node_id` 串联，组末用约定字符串回到牌堆）
- **关卡推进可视化**：右下角牌堆 + 右方翻开队列（牌堆正上"移动一格"动效）
- **5 种牌堆操控效果**复用 `EffectStack`，作为标准 `BaseEffect` 子类
- **存档可中断/恢复**：记录当前关、当前牌、剩余牌堆
- **数据化**：周目配置迁移到 `Data/Runs/demo_run.tres`，关卡塔罗牌组在 `Data/Decks/*.tres`，22 张牌定义在 `Data/Tarots/**/*.tres`，周目级特殊牌池 `Data/Tarots/Special/*.tres`

### 1.3 不在本期范围
- 塔罗牌的"占卜含义"/"吉凶预兆"等机制（仅作节点入口载体 + 操控对象）
- 多周目并存切换
- 0-21 塔罗牌外的"自定义塔罗牌"暂不开放（架构允许后续扩展）

---

## 2. 名词与符号约定

| 术语 | 定义 |
|---|---|
| **周目（Run）** | 一局完整游戏 = 一个剧本，对应一个 `RunConfig` |
| **关（Stage）** | 周目下的一章，对应一副 `TarotDeck`，关末翻出 is_stage_end 牌结束 |
| **塔罗牌（TarotCard）** | 关内的流程单元，持有一个入口节点 `entry_node_id`，节点链组末回到牌堆 |
| **节点组** | 一张塔罗牌背后的一组 `ExploreNodeBase`，组内通过 `next_node_id` 串联 |
| **牌堆（deck_pending）** | 该关未翻的塔罗牌序列（线性列表，顶在数组末尾） |
| **翻开队列（deck_revealed）** | 已翻完的塔罗牌历史（最早翻的在数组开头） |
| **`$tarot_reveal`** | 组末节点的 `next_node_id` 约定特殊值，表示"组结束，回到塔罗堆等待翻下一张" |
| **`$stage_end`** | 末张牌对应的组末节点的 `next_node_id` 约定特殊值，表示"关结束，进入下一关" |
| **`$run_end`** | 末关末张牌组末节点的 `next_node_id` 约定特殊值，表示"周目结束，触发结算" |
| **special_tarot_pool** | 周目级共享特殊塔罗牌池，跨关可被 insert_card 调用，**移除式**（用后从池中移除） |
| **save_version** | 存档 schema 版本号，旧版不兼容即删 |

特殊串使用 `$` 前缀避免与用户定义的节点 id 冲突。

---

## 3. 系统架构

### 3.1 数据流总览

```
┌──────────────────────────────────────────────────────────────────┐
│  周目（RunConfig .tres）                                          │
│  character_data / starting_gold / start_stage_id                   │
│  stages: Array[TarotDeck]  +  special_tarot_pool: Array[TarotCard] │
└────────────────────────────┬─────────────────────────────────────┘
                             │
        ┌────────────────────┼──────────────────────┐
        ▼                    ▼                      ▼
   关 1 (TarotDeck)    关 2 (TarotDeck)   ...   关 K
   cards + hidden_cards + node_pool(每张牌)        │
        │                                            │
        ▼ (洗牌,见 §6.1)                              │
   TarotState (run_state.tarot_state)                 │
   deck_pending / deck_consuming / deck_revealed      │
   discarded_in_stage / current_card_id               │
   special_tarot_pool (运行时副本)                     │
        │                                              │
        ▼ (玩家点击牌堆 → Events.tarot_pile_clicked)   │
   RunManager.reveal_next_tarot()                     │
   ├ apply on_reveal_effect (StatEffect)              │
   ├ apply on_reveal_manipulations (EffectStack 异步) │
   ├ emit Events.tarot_card_revealed                  │
   └ (不 await UI 动画, 直接返回)                     │
        │                                              │
        ▼ TarotRevealAnim 监听 tarot_card_revealed     │
   全屏翻牌动画 0.5s + Strip 入场动画                 │
   完成 emit Events.tarot_ready_to_enter_node         │
        │                                              │
        ▼ ExplorationManager 监听                      │
   进入 card.entry_node_id 节点                       │
   节点链推进至组末 → next_node_id = $tarot_reveal    │
        │                                              │
        ▼ run_state.advance_to("$tarot_reveal")       │
   _handle_tarot_directive:                           │
   - $tarot_reveal → phase = AWAITING_TAROT_REVEAL    │
   - $stage_end   → 切关 + start_stage + AWAITING     │
   - $run_end     → phase = COMPLETE → emit run_completed │
```

### 3.2 关键决策（v2 含拍板项）

| 编号 | 决策 | 理由 |
|---|---|---|
| **D1** | 组末用 `next_node_id = "$tarot_reveal"` 等约定特殊串 | 最小改动，沿用 `next_node_id` 寻路机制；`$` 前缀避免与节点 id 冲突 |
| **D2** | 塔罗管理并入 `RunManager` + `RunState`，新增子模块 `TarotState`，不新建 autoload | 全局单例已多，塔罗状态本质是周目流程状态的一部分 |
| **D3** | 战斗节点（BOSS/精英）与叙事节点平权，由塔罗牌承载 | "世界"末张天然对应关末 BOSS |
| **D4** | 翻牌动画 0.5s 内 ExplorationManager 不进入入口节点，由 `Events.tarot_ready_to_enter_node` 信号触发进入 | 仪式感优先；动画由 UI 自管，主流程通过信号解耦 |
| **D5** | 翻下一张塔罗牌由玩家手动点击牌堆触发（首张 stage_start 除外：进关自动翻） | 节奏可控 |
| **D6** ⚡ | **`EffectStack.resolve_all()` 升级为协程并 `await effect.execute(...)`**；现有所有调用方（SkillResolver / battle_controller / tests）同步补 await；新增 P1.5 阶段做战斗回归测试 | `choose_one_of_three` 必须异步等玩家选择。`scry_effect.gd:66` 已有 `await ChoiceService` 先例，是可行模式 |
| **D7** ⚡ | **`RunState` 引入 `enum Phase { IN_NODE, AWAITING_TAROT_REVEAL, STAGE_TRANSITION, COMPLETE }`**，废弃 `current_node_id == ""` 判断周目结束的语义 | 塔罗 `$tarot_reveal` 会使 phase 转入 AWAITING 而非清空 current_node_id；旧空串判断会误触发 run_completed |
| **D8** ⚡ | 存档 schema 顶加 `save_version: int = 2`，旧版（< 2）检测即删，不做向后数据迁移 | 旧版"扁平节点 id"在新版"塔罗分组"结构里找不到 phase 归属，数据迁移不可调和；项目无玩家基础不值得兼容 |
| **D9** ⚡ | `RunConfig.nodes` 字段标记为 **DEPRECATED**，运行时 `get_node_by_id()` 只查 `stages`，**绝不 fallback 到 nodes**；nodes 仅保留为数据迁移工具识别用 | 双源查询会导致 BattleNode ref 泄漏 / 奖励双发；P2 完成后 demo_run.tres 的 nodes 字段清空 |
| **D10** ⚡ | 翻牌动画由 Events 信号驱动，`RunManager.reveal_next_tarot()` 完成 effect 应用后 emit `tarot_card_revealed` 后即返回；`TarotRevealAnim` 监听该信号自播 0.5s，完成 emit `tarot_ready_to_enter_node(card)`；`ExplorationManager` 监听后调用 `enter_node` | autoload 不持有 scene 节点引用；信号驱动解耦主流程与 UI |
| **Q-A** | 关末牌由关卡设计者自定 is_stage_end（不必都是"世界"） | 剧情感更强（stage1 末 = 力量、stage3 末 = 世界）等 |
| **Q-B** | 翻牌动画结束后 0.3s 自动进入节点 | 节奏紧凑 |
| **Q-C** | `choose_one_of_three` 主流程阻塞 await ChoiceService | 已有先例，简单直接 |
| **Q-D** | 周目级共享 `special_tarot_pool: Array[TarotCard]`；insert_card 按 id 或 tag 从此池查找；**移除式**：被插入某关后从池中移除，不能被其它关再次插入 | 跨关动态资源池，严格控制独特牌不重复 |

⚡ = v1→v2 新增/修订项

---

## 4. 类设计

### 4.1 新增类

#### 4.1.1 `CustomResources/tarot_card.gd`

```gdscript
class_name TarotCard
extends Resource

# 身份
@export var card_id: String = ""               # 塔罗牌类型 id
@export var display_name: String = ""
@export var major_arcana_index: int = -1       # 0-21 大阿尔卡那编号(对应美术)
@export_multiline var description: String = ""

# 视觉
@export var art_texture: Texture2D            # 正面图
@export var back_texture: Texture2D           # 背面图(可空用默认)

# 流程
@export var entry_node_id: String = ""         # 翻牌后跳转的第一个节点 id
@export var is_stage_end: bool = false
@export var is_stage_start: bool = false

# 标签
@export var tags: PackedStringArray = PackedStringArray()  # 用于 5 种操控筛选

# 翻开前效果(可选)
@export var on_reveal_effect: StatEffect = null  # 进入入口节点前对 CharacterStats 应用

# 翻开时牌堆操控效果(可选)
@export var on_reveal_manipulations: Array[ConfiguredEffect] = []  # 进入节点前压入 EffectStack

# 节点池(本牌对应的节点链所有节点实例)
# entry_node_id 必须在 node_pool 内; 其它节点按 next_node_id 在 node_pool 内链接
@export var node_pool: Array[ExploreNodeBase] = []
```

注：v2 把"节点池"放进 TarotCard 而非 RunConfig 顶层，让每张牌的节点自包含，便于 .tres 编辑器中编辑。

#### 4.1.2 `CustomResources/tarot_deck.gd` — 关卡塔罗牌组

```gdscript
class_name TarotDeck
extends Resource

@export var deck_id: String = ""
@export var display_name: String = ""
@export_multiline var description: String = ""

# 牌池(初洗前的固定顺序); 第一张必须 is_stage_start=true; 末张必须 is_stage_end=true
@export var cards: Array[TarotCard] = []

# 隐藏牌池(本关内可被 insert_card 动态插入的额外牌, 不参与初始洗牌)
@export var hidden_cards: Array[TarotCard] = []

# 顺序锚点(洗牌约束): [{before: card_id_a, after: card_id_b}, ...]
# 洗牌时保证 before 在 after 之前
@export var order_constraints: Array[Dictionary] = []

# 关末结算(自动执行的 StatEffect)
@export var stage_complete_effect: StatEffect = null

# 运行时辅助
func get_card_by_id(card_id: String) -> TarotCard:
    for c in cards:
        if c.card_id == card_id:
            return c
    for c in hidden_cards:
        if c.card_id == card_id:
            return c
    return null
```

#### 4.1.3 `Core/Tarot/tarot_state.gd` — 运行时塔罗状态

```gdscript
class_name TarotState
extends RefCounted

# 当前关
var current_stage_index: int = 0

# 牌堆
var deck_pending: Array[String] = []           # 未翻(顶在末尾)
var deck_consuming: Array[String] = []         # 已翻未消化(顶在末尾)
var deck_revealed: Array[String] = []          # 历史翻完(最早翻的开始)
var discarded_in_stage: Array[String] = []     # 被操控效果剔除/丢弃的牌(本关不可再用)

# 当前位置
var current_card_id: String = ""

# 周目级特殊牌池副本(从 RunConfig.special_tarot_pool 拷贝, 移除式)
var special_tarot_pool: Array[TarotCard] = []

# RNG
var stage_rng: RandomNumberGenerator = null


# =========================================================
# 关卡启动(洗牌)
# =========================================================
func start_stage(deck: TarotDeck, run_seed: int, special_pool: Array[TarotCard]) -> void:
    var shuffled := _shuffle_with_constraints(deck, run_seed)
    deck_pending = shuffled
    deck_consuming.clear()
    deck_revealed.clear()
    discarded_in_stage.clear()
    special_tarot_pool = special_pool.duplicate()
    stage_rng = RandomNumberGenerator.new()
    stage_rng.seed = run_seed


## 翻开下一张牌
func reveal_next(deck: TarotDeck) -> TarotCard:
    if deck_pending.is_empty():
        return null
    var card_id := deck_pending.pop_back()
    var card := deck.get_card_by_id(card_id)
    if card == null:
        # fallback: 从特殊池中找
        for sc in special_tarot_pool:
            if sc.card_id == card_id:
                card = sc
                break
    if card == null:
        push_warning("[TarotState] reveal_next: 未找到 card: %s" % card_id)
        return null
    deck_consuming.push_back(card_id)
    current_card_id = card_id
    return card


## 标记当前牌消化完毕
func consume_current() -> void:
    if deck_consuming.is_empty():
        return
    var consumed := deck_consuming.pop_back()
    deck_revealed.push_back(consumed)
    current_card_id = ""


## 关是否结束
func is_stage_complete() -> bool:
    return deck_pending.is_empty() and deck_consuming.is_empty()

func get_pending_count() -> int:
    return deck_pending.size()


## 从 special_tarot_pool 找牌(用后移除)
func take_special_card(card_id: String) -> TarotCard:
    for i in range(special_tarot_pool.size()):
        if special_tarot_pool[i].card_id == card_id:
            var card := special_tarot_pool[i]
            special_tarot_pool.remove_at(i)
            return card
    return null

func take_special_card_by_tag(tag: String) -> TarotCard:
    for i in range(special_tarot_pool.size()):
        if tag in special_tarot_pool[i].tags:
            var card := special_tarot_pool[i]
            special_tarot_pool.remove_at(i)
            return card
    return null


# =========================================================
# 洗牌(含固定首尾 + 顺序约束)
# =========================================================
func _shuffle_with_constraints(deck: TarotDeck, run_seed: int) -> Array[String]:
    var cards := deck.cards
    if cards.is_empty():
        return []
    # 找 start / end
    var start_card: TarotCard = null
    var end_card: TarotCard = null
    var middle_pool: Array[TarotCard] = []
    for c in cards:
        if c.is_stage_start:
            if start_card != null:
                push_warning("[TarotDeck] 多张 is_stage_start, 仅取首张")
                continue
            start_card = c
        elif c.is_stage_end:
            if end_card != null:
                push_warning("[TarotDeck] 多张 is_stage_end, 仅取首张")
                continue
            end_card = c
        else:
            middle_pool.append(c)
    if start_card == null:
        push_warning("[TarotDeck] 无 is_stage_start 牌")
    if end_card == null:
        push_warning("[TarotDeck] 无 is_stage_end 牌")
    # Fisher-Yates + 拒绝采样
    var rng := RandomNumberGenerator.new()
    rng.seed = run_seed
    var constraints := deck.order_constraints
    var attempts := 0
    var candidate: Array[TarotCard] = []
    while attempts < 100:
        attempts += 1
        candidate = middle_pool.duplicate()
        # Fisher-Yates
        for i in range(candidate.size() - 1, 0, -1):
            var j := rng.randi_range(0, i)
            var tmp := candidate[i]
            candidate[i] = candidate[j]
            candidate[j] = tmp
        if _check_constraints(candidate, constraints):
            break
    if not _check_constraints(candidate, constraints):
        # 退化: 拓扑排序(简化: 直接用原顺序)
        candidate = middle_pool.duplicate()
        push_warning("[TarotDeck] 100 次洗牌未满足约束, 退化用原顺序")
    # 组装结果: [start] + middle + [end]  (顶在数组末尾)
    var result: Array[String] = []
    if end_card != null:
        result.push_back(end_card.card_id)   # 末位 = 顶(最后翻)
    for c in candidate:
        result.push_back(c.card_id)
    if start_card != null:
        result.push_back(start_card.card_id)  # 首位 = 底(最先翻)
    # 但实际 deck_pending 顶在末尾, 我们想让 start 牌最先翻 = 顶在末尾
    # 上面顺序反了, 修正:
    result.clear()
    if start_card != null:
        result.push_back(start_card.card_id)  # 先放 start
    for c in candidate:
        result.append(c.card_id)
    if end_card != null:
        result.append(end_card.card_id)
    # 现在数组是 [start, ...middle, end]
    # reveal_next 弹的是数组 pop_back() 即末位 end_card - 错! 应该先弹 start
    # 反转数组: [end, ...middle_reversed, start]
    result.reverse()
    # 现在 pop_back 弹 start, 然后 middle, 最后 end
    return result


func _check_constraints(candidate: Array[TarotCard], constraints: Array[Dictionary]) -> bool:
    var pos: Dictionary = {}
    for i in range(candidate.size()):
        pos[candidate[i].card_id] = i
    for c in constraints:
        var before_id: String = c.get("before", "")
        var after_id: String = c.get("after", "")
        var before_pos: int = int(pos.get(before_id, -1))
        var after_pos: int = int(pos.get(after_id, -1))
        if before_pos < 0 or after_pos < 0:
            continue   # 不在 middle_pool 中忽略
        if before_pos >= after_pos:
            return false   # before 应在 after 之前(pos 更小)
    return true


# =========================================================
# 存档
# =========================================================
func export_save() -> Dictionary:
    return {
        "current_stage_index": current_stage_index,
        "deck_pending": deck_pending,
        "deck_consuming": deck_consuming,
        "deck_revealed": deck_revealed,
        "discarded_in_stage": discarded_in_stage,
        "current_card_id": current_card_id,
        "special_tarot_pool_ids": special_tarot_pool.map(func(c): return c.card_id),
    }


func load_from_save(data: Dictionary, run_config: RunConfig) -> void:
    current_stage_index = int(data.get("current_stage_index", 0))
    deck_pending = []
    for id in data.get("deck_pending", []): deck_pending.append(str(id))
    deck_consuming = []
    for id in data.get("deck_consuming", []): deck_consuming.append(str(id))
    deck_revealed = []
    for id in data.get("deck_revealed", []): deck_revealed.append(str(id))
    discarded_in_stage = []
    for id in data.get("discarded_in_stage", []): discarded_in_stage.append(str(id))
    current_card_id = str(data.get("current_card_id", ""))
    var saved_ids: Array = data.get("special_tarot_pool_ids", [])
    special_tarot_pool.clear()
    if run_config:
        for card in run_config.special_tarot_pool:
            if card.card_id in saved_ids:
                special_tarot_pool.append(card)
```

#### 4.1.4 `Core/Effects/tarot_manipulation_effect.gd` — 5 种操控效果

```gdscript
class_name TarotManipulationEffect
extends BaseEffect

# params 结构:
# {
#   "manipulation_type": "insert_card" | "delay_card" | "remove_by_tag"
#                      | "fetch_by_tag" | "choose_one_of_three",
#   ... (见 §7)
# }

func execute(context: Dictionary) -> void:
    var tarot_state: TarotState = context.get("tarot_state")
    var run_config: RunConfig = context.get("run_config")
    var manipulation: String = params.get("manipulation_type", "")
    match manipulation:
        "insert_card":         await _do_insert_card(tarot_state, run_config)
        "delay_card":          _do_delay_card(tarot_state)
        "remove_by_tag":       _do_remove_by_tag(tarot_state, run_config)
        "fetch_by_tag":        _do_fetch_by_tag(tarot_state, run_config)
        "choose_one_of_three": await _do_choose_three(tarot_state, run_config, context)
        _: push_warning("[TarotManipulationEffect] 未知 manipulation: %s" % manipulation)

# execute 内含 await, 隐式成协程; 符合 D6 EffectStack 升级要求
# 各分支实现见 §7
```

#### 4.1.5 不新增 ExploreNodeBase 子类

D1 决策下，组末节点用 `next_node_id = "$tarot_reveal"` 即可，由 `ExplorationManager` 统一识别。

### 4.2 修改类

#### 4.2.1 `CustomResources/run_config.gd`

```gdscript
class_name RunConfig
extends Resource

@export var run_id: String = ""
@export var display_name: String = ""
@export var character_data: CharacterData = null
@export var starting_gold: int = 0
@export var max_deck_size: int = 108

# 多关塔罗牌组(替代 nodes 字段)
@export var stages: Array[TarotDeck] = []
@export var start_stage_id: String = ""

# 周目级特殊塔罗牌池(Q-D: 跨关共享, 移除式)
@export var special_tarot_pool: Array[TarotCard] = []

# [DEPRECATED] nodes 字段 - 仅供数据迁移工具识别, 运行时不查询(D9)
@export var nodes: Array[ExploreNodeBase] = []

# 运行时索引缓存
var _nodes_index: Dictionary = {}
var _index_built: bool = false


# =========================================================
# 公开接口
# =========================================================
func get_stage_by_id(stage_id: String) -> TarotDeck:
    for s in stages:
        if s.deck_id == stage_id:
            return s
    push_error("[RunConfig] 未找到 stage: %s" % stage_id)
    return null

func get_start_stage() -> TarotDeck:
    if not start_stage_id.is_empty():
        return get_stage_by_id(start_stage_id)
    return stages[0] if not stages.is_empty() else null

func get_tarot_card(stage_id: String, card_id: String) -> TarotCard:
    var stage := get_stage_by_id(stage_id)
    if stage:
        return stage.get_card_by_id(card_id)
    return null

## 节点查找 - 仅查 stages, **绝不 fallback 到 nodes**(D9)
func get_node_by_id(node_id: String) -> ExploreNodeBase:
    if node_id.is_empty():
        return null
    _ensure_index()
    return _nodes_index.get(node_id, null)

## 在 run_config 范围内找塔罗牌
func find_tarot_card_anywhere(card_id: String) -> TarotCard:
    for s in stages:
        var c := s.get_card_by_id(card_id)
        if c: return c
    for c in special_tarot_pool:
        if c.card_id == card_id: return c
    return null


# =========================================================
# 内部实现
# =========================================================
func _ensure_index() -> void:
    if _index_built: return
    _nodes_index.clear()
    for deck in stages:
        for card in deck.cards:
            _index_card_chain(card)
        for hidden in deck.hidden_cards:
            _index_card_chain(hidden)
    _index_built = true

func _index_card_chain(card: TarotCard) -> void:
    var cur_id := card.entry_node_id
    var safety := 0
    while not cur_id.is_empty() and not cur_id.begins_with("$") and safety < 100:
        safety += 1
        var node := _lookup_node_in_card_pool(cur_id, card)
        if node == null:
            # 也可能在同 deck 其他卡 pool 中(节点被多张牌共享)
            node = _lookup_node_in_stages_nodepool(cur_id)
        if node == null:
            push_warning("[RunConfig] card:%s 引用节点 %s 未找到" % [card.card_id, cur_id])
            return
        if _nodes_index.has(node.id):
            # 同节点被多张牌引用 - 警告但不致命
            return
        _nodes_index[node.id] = node
        cur_id = node.next_node_id

func _lookup_node_in_card_pool(node_id: String, card: TarotCard) -> ExploreNodeBase:
    for n in card.node_pool:
        if n.id == node_id:
            return n
    return null

func _lookup_node_in_stages_nodepool(node_id: String) -> ExploreNodeBase:
    for deck in stages:
        for card in deck.cards:
            for n in card.node_pool:
                if n.id == node_id:
                    return n
            for hidden in deck.hidden_cards:
                for n in hidden.node_pool:
                    if n.id == node_id:
                        return n
    return null

func get_node_count() -> int:
    _ensure_index()
    return _nodes_index.size()

func get_card_count() -> int:
    var n := 0
    for s in stages:
        n += s.cards.size()
    return n
```

#### 4.2.2 `Core/Run/run_state.gd` (v2 完整重写)

```gdscript
class_name RunState
extends RefCounted

# =========================================================
# 周目运行时状态 (v2)
# 重大变更(D7): 引入 enum Phase, 废弃 current_node_id 空串判断完成的语义
# =========================================================

var run_config: RunConfig = null

# -------------------------
# 流程进度 (D7)
# -------------------------
enum Phase {
    IN_NODE,                 # 正在执行某节点
    AWAITING_TAROT_REVEAL,   # 等待玩家点击牌堆翻下一张
    STAGE_TRANSITION,        # 关卡切换中(瞬间态, 转入 AWAITING 后由 UI 决定何时翻首张)
    COMPLETE,                # 周目结束
}

var phase: Phase = Phase.AWAITING_TAROT_REVEAL
var current_node_id: String = ""   # 当前节点 id; phase=IN_NODE 时有效
var visited_node_ids: Array[String] = []

# 随机种子
var run_seed: int = 0
var rng: RandomNumberGenerator = null

# 塔罗状态
var tarot_state: TarotState = null


# =========================================================
# 初始化
# =========================================================
func init(config: RunConfig) -> void:
    if config == null:
        push_error("[RunState] init: config 为空")
        return
    run_config = config
    run_seed = config.run_id.hash() if not config.run_id.is_empty() else randi()
    rng = RandomNumberGenerator.new()
    rng.seed = run_seed
    tarot_state = TarotState.new()
    var first_stage := config.get_start_stage()
    tarot_state.start_stage(first_stage, run_seed, config.special_tarot_pool)
    phase = Phase.AWAITING_TAROT_REVEAL
    # D5: 首张 stage_start 自动翻 - 由 ExplorationManager 看到 phase=AWAITING 后
    #     检测 tarot_state.deck_revealed 为空(刚启动新关) 时自动触发
    Log.d("[RunState] 周目初始化: %s (起点关=%s, 塔罗牌数=%d, seed=%d)" % [
        config.display_name,
        first_stage.deck_id if first_stage else "?",
        tarot_state.get_pending_count(), run_seed
    ])


func load_from_save(save_data: Dictionary) -> void:
    current_node_id = str(save_data.get("current_node_id", ""))
    visited_node_ids.clear()
    for id in save_data.get("visited_node_ids", []):
        visited_node_ids.append(str(id))
    run_seed = int(save_data.get("run_seed", 0))
    rng = RandomNumberGenerator.new()
    rng.seed = run_seed
    tarot_state = TarotState.new()
    tarot_state.load_from_save(save_data.get("tarot_state", {}), run_config)
    var saved_phase := int(save_data.get("phase", Phase.AWAITING_TAROT_REVEAL))
    phase = saved_phase as Phase
    Log.d("[RunState] 从存档恢复: phase=%s, current_node=%s" % [phase, current_node_id])


func export_save() -> Dictionary:
    return {
        "phase": int(phase),
        "current_node_id": current_node_id,
        "visited_node_ids": visited_node_ids,
        "run_seed": run_seed,
        "run_config_id": run_config.run_id if run_config else "",
        "tarot_state": tarot_state.export_save() if tarot_state else {},
    }


# =========================================================
# 节点查询
# =========================================================
func get_node_by_id(node_id: String) -> ExploreNodeBase:
    if run_config == null:
        push_error("[RunState] run_config 为空")
        return null
    return run_config.get_node_by_id(node_id)

func get_current_node() -> ExploreNodeBase:
    if phase != Phase.IN_NODE:
        return null
    return get_node_by_id(current_node_id)


# =========================================================
# Phase 查询 (D7 不再用空串)
# =========================================================
func is_complete() -> bool:
    return phase == Phase.COMPLETE

func is_awaiting_tarot_reveal() -> bool:
    return phase == Phase.AWAITING_TAROT_REVEAL

func is_in_node() -> bool:
    return phase == Phase.IN_NODE


# =========================================================
# 流程推进
# =========================================================
## 推进到指定节点
## node_id 可以是: 真实节点 id / "$tarot_reveal" / "$stage_end" / "$run_end"
func advance_to(node_id: String) -> void:
    if node_id.begins_with("$"):
        _handle_tarot_directive(node_id)
        return
    if not current_node_id.is_empty():
        visited_node_ids.append(current_node_id)
    current_node_id = node_id
    phase = Phase.IN_NODE
    Log.d("[RunState] advance_to 节点: %s (visited=%d)" % [node_id, visited_node_ids.size()])


## 内部: 处理塔罗指令串
func _handle_tarot_directive(d: String) -> void:
    match d:
        "$tarot_reveal":
            tarot_state.consume_current()
            current_node_id = ""
            phase = Phase.AWAITING_TAROT_REVEAL
            Log.d("[RunState] $tarot_reveal: 当前牌已消化, 进入 AWAITING_TAROT_REVEAL")
        "$stage_end":
            var next_idx := tarot_state.current_stage_index + 1
            if run_config == null or next_idx >= run_config.stages.size():
                phase = Phase.COMPLETE
                current_node_id = ""
                Log.d("[RunState] $stage_end: 已是末关, 周目结束")
            else:
                var next_stage := run_config.stages[next_idx]
                tarot_state.start_stage(next_stage, run_seed, run_config.special_tarot_pool)
                phase = Phase.AWAITING_TAROT_REVEAL
                Log.d("[RunState] $stage_end: 推进到关 %s" % next_stage.deck_id)
        "$run_end":
            phase = Phase.COMPLETE
            current_node_id = ""
            Log.d("[RunState] $run_end: 周目结束")
        _:
            push_warning("[RunState] 未知塔罗指令: %s" % d)


func has_visited(node_id: String) -> bool:
    return node_id in visited_node_ids
```

#### 4.2.3 `Global/run_manager.gd` (改造重点)

```gdscript
extends Node

# 沿用常量
const MAIN_MENU_SCENE := "res://Scenes/UI/main_menu.tscn"
const EXPLORATION_SCENE := "res://Scenes/Exploration/exploration.tscn"
const BATTLE_SCENE := "res://Battle/battle.tscn"
const CHARACTER_STATS_SCRIPT := preload("res://Core/Character/character_stats.gd")
const DEMO_RUN_CONFIG := preload("res://Data/Runs/demo_run.tres")  # v2 直接读 .tres

# 沿用运行时变量
var run_state: RunState = null
var character_stats: CharacterStats = null
var _pending_battle_node: BattleNode = null
var _last_battle_result: String = ""

# v2 新增: 塔罗操控栈(与 SkillResolver 那个独立, 避免跨场景生命周期问题)
var _tarot_effect_stack: EffectStack = null


# =========================================================
# 周目生命周期
# =========================================================
func start_new_demo_run() -> void:
    var config := DEMO_RUN_CONFIG
    character_stats = CHARACTER_STATS_SCRIPT.new()
    character_stats.init_from_data(config.character_data)
    if character_stats.loop_count == 0:
        character_stats.loop_count = 1
    run_state = RunState.new()
    run_state.init(config)
    _tarot_effect_stack = EffectStack.new()
    Log.s("新周目已启动：%s" % config.display_name, "SYSTEM")
    _transition_to_exploration()


func load_saved_run() -> bool:
    if not SaveManager.has_save():
        return false
    var save_data := SaveManager.load_game()
    if save_data.is_empty():
        return false
    # D8: 存档版本检查(SaveManager.load_game 已做一次, 这里再保险)
    var saved_version := int(save_data.get("save_version", 0))
    if saved_version < SaveManager.CURRENT_SAVE_VERSION:
        Log.s("存档版本不兼容", "SYSTEM")
        return false
    var config := DEMO_RUN_CONFIG
    run_state = RunState.new()
    run_state.run_config = config
    run_state.load_from_save(save_data["run_state"])
    character_stats = CHARACTER_STATS_SCRIPT.new()
    character_stats.init_from_data(config.character_data)
    character_stats.load_from_save(save_data["character_stats"])
    _tarot_effect_stack = EffectStack.new()
    Log.s("存档已加载: phase=%s" % run_state.phase, "SYSTEM")
    _transition_to_exploration()
    return true


# 沿用 end_run / _transition_to_* / _do_change_scene 不变


# =========================================================
# 塔罗翻牌 (v2 新增, D10 信号驱动)
# =========================================================
## 翻下一张塔罗牌
## 由 Events.tarot_pile_clicked 信号触发(玩家点击牌堆)
## 或由 ExplorationManager 在新关启动时自动触发(首张 stage_start)
func reveal_next_tarot() -> TarotCard:
    if run_state == null or run_state.tarot_state == null:
        push_warning("[RunManager] reveal_next_tarot: 无活跃周目")
        return null
    var stage := get_current_stage()
    var card := run_state.tarot_state.reveal_next(stage)
    if card == null:
        Log.s("牌堆已空, 无牌可翻", "TAROT")
        return null
    Log.s("翻开塔罗牌: %s (%s) - 进入节点 %s" % [card.display_name, card.card_id, card.entry_node_id], "TAROT")
    # 翻牌前效果
    if card.on_reveal_effect:
        card.on_reveal_effect.apply(character_stats)
    # 翻牌前操控效果(异步, D6)
    if not card.on_reveal_manipulations.is_empty():
        await _execute_tarot_manipulations(card)
    # 广播翻牌事件 - 由 TarotRevealAnim 监听播动画
    Events.tarot_card_revealed.emit(card.card_id, run_state.tarot_state.current_stage_index)
    return card


func get_current_stage() -> TarotDeck:
    if run_state == null or run_state.run_config == null:
        return null
    var idx := run_state.tarot_state.current_stage_index
    if idx < 0 or idx >= run_state.run_config.stages.size():
        return null
    return run_state.run_config.stages[idx]


## 异步执行塔罗操控效果链(D6: await resolve_all)
func _execute_tarot_manipulations(card: TarotCard) -> void:
    if _tarot_effect_stack == null:
        _tarot_effect_stack = EffectStack.new()
    var context := {
        "tarot_state": run_state.tarot_state,
        "run_config": run_state.run_config,
        "source_card_id": card.card_id,
        "character_stats": character_stats,
        "deck_manager": null,
        "player_controller": null,
    }
    for ce in card.on_reveal_manipulations:
        var script_path: String = ce.effect_script_path
        var script: Script = load(script_path)
        if script == null:
            push_warning("[RunManager] 无法加载 effect script: %s" % script_path)
            continue
        var effect: BaseEffect = script.new()
        effect.setup(ce.params)
        _tarot_effect_stack.push(effect, context)
    await _tarot_effect_stack.resolve_all()


# =========================================================
# 战斗节点入口 (沿用, 但 _pending_battle_node 现在从塔罗牌 node pool 拿)
# =========================================================
func start_battle(node: BattleNode) -> void:
    _pending_battle_node = node
    SaveManager.save_game()
    call_deferred("_do_change_scene", BATTLE_SCENE)


func on_battle_resolved(result: String) -> void:
    _last_battle_result = result
    if result == "Victorious!" and _pending_battle_node != null:
        _grant_battle_rewards(_pending_battle_node)
    _transition_to_exploration()


# 接口查询
func get_pending_battle_config() -> BattleConfig:
    return _pending_battle_node.battle_config if _pending_battle_node != null else null

func get_pending_battle_node() -> BattleNode:
    return _pending_battle_node

func clear_pending_battle() -> void:
    _pending_battle_node = null
    _last_battle_result = ""

func get_last_battle_result() -> String:
    return _last_battle_result


# =========================================================
# 塔罗状态查询(供 UI)
# =========================================================
func get_pending_deck_count() -> int:
    if run_state == null or run_state.tarot_state == null:
        return 0
    return run_state.tarot_state.get_pending_count()

func get_revealed_deck_cards() -> Array:
    if run_state == null or run_state.tarot_state == null:
        return []
    var stage := get_current_stage()
    if stage == null:
        return []
    var result: Array = []
    for id in run_state.tarot_state.deck_revealed:
        var c := stage.get_card_by_id(id)
        if c:
            result.append(c)
    return result

func get_current_tarot_card() -> TarotCard:
    if run_state == null or run_state.tarot_state == null:
        return null
    var id := run_state.tarot_state.current_card_id
    if id.is_empty():
        return null
    var stage := get_current_stage()
    if stage:
        return stage.get_card_by_id(id)
    return null
```

#### 4.2.4 `Scenes/Exploration/exploration_manager.gd` (v2 改造)

```gdscript
class_name ExplorationManager
extends Node2D

enum State {
    IDLE, IN_NARRATIVE, IN_CHOICE, IN_BATTLE, IN_SHOP, COMPLETE,
    AWAITING_TAROT_REVEAL,  # v2 新
}

var state: State = State.IDLE
var current_node: ExploreNodeBase = null


func _ready() -> void:
    # 信号连接(沿用 + 新增)
    Events.narrative_continue_requested.connect(_on_narrative_continue)
    Events.event_choice_selected.connect(_on_choice_selected)
    Events.shop_closed.connect(_on_shop_closed)
    Events.run_completed.connect(_on_run_completed)
    Events.tarot_card_revealed.connect(_on_tarot_card_revealed)
    Events.tarot_ready_to_enter_node.connect(_on_tarot_ready_to_enter)
    Events.tarot_pile_clicked.connect(_on_tarot_pile_clicked)

    if RunManager.run_state == null:
        return

    if not RunManager.get_last_battle_result().is_empty():
        # 战斗返回路径
        current_node = RunManager.get_pending_battle_node()
        _on_battle_returned(RunManager.get_last_battle_result())
        RunManager.clear_pending_battle()
    else:
        _enter_current_phase()


## 根据 phase 决定何时翻牌或进入节点
func _enter_current_phase() -> void:
    match RunManager.run_state.phase:
        RunState.Phase.AWAITING_TAROT_REVEAL:
            # 检查是否新关启动(deck_revealed 空 + deck_consuming 空) → 自动翻首张
            var ts := RunManager.run_state.tarot_state
            if ts.deck_revealed.is_empty() and ts.deck_consuming.is_empty():
                Log.d("[ExplorationManager] 新关启动, 自动翻首张 stage_start")
                await RunManager.reveal_next_tarot()
            else:
                state = State.AWAITING_TAROT_REVEAL
                # UI: 高亮 TarotPile 闪烁提示可点击
        RunState.Phase.IN_NODE:
            _enter_current_node()
        RunState.Phase.COMPLETE:
            Events.run_completed.emit()
        RunState.Phase.STAGE_TRANSITION:
            # 瞬间态, 不应停留, 自动转 AWAITING
            _enter_current_phase()


## 玩家点击 TarotPile 触发
func _on_tarot_pile_clicked() -> void:
    if state != State.AWAITING_TAROT_REVEAL:
        return
    await RunManager.reveal_next_tarot()


## RunManager.reveal_next_tarot 完成操控效果后 emit 此信号
## 不直接进入节点, 等 TarotRevealAnim 播完动画再 emit tarot_ready_to_enter_node
func _on_tarot_card_revealed(card_id: String, stage_index: int) -> void:
    Log.d("[ExplorationManager] 翻牌事件: %s (stage=%d)" % [card_id, stage_index])
    # 等待 TarotRevealAnim 自管动画, 完成后 emit tarot_ready_to_enter_node


## 翻牌动画完成, 进入入口节点(D10)
func _on_tarot_ready_to_enter(card: TarotCard) -> void:
    Log.d("[ExplorationManager] 进入塔罗牌入口节点: %s" % card.entry_node_id)
    RunManager.run_state.advance_to(card.entry_node_id)
    _enter_current_node()


func _enter_current_node() -> void:
    if RunManager.run_state == null or not RunManager.run_state.is_in_node():
        return
    var node := RunManager.run_state.get_current_node()
    if node == null:
        push_error("[ExplorationManager] 当前节点未找到: %s" % RunManager.run_state.current_node_id)
        return
    current_node = node
    Events.node_entered.emit(node.id)
    if not node.can_enter(RunManager.character_stats):
        _advance_to(node.next_node_id)
        return
    # 沿用: 背景, enter_effect, completion_flags
    if node.background:
        background_rect.texture = node.background
        background_rect.visible = true
    else:
        background_rect.visible = false
    if node.has_enter_effect():
        node.on_enter_effect.apply(RunManager.character_stats)
    for flag in node.completion_flags:
        RunManager.character_stats.add_flag(flag)
    # 按类型分发
    if node is NarrativeNode:
        _enter_narrative(node as NarrativeNode)
    elif node is ChoiceNode:
        _enter_choice(node as ChoiceNode)
    elif node is BattleNode:
        _enter_battle(node as BattleNode)
    elif node is ShopNode:
        _enter_shop(node as ShopNode)
    elif node is SettlementNode:
        _enter_settlement(node as SettlementNode)


## v2 改造: _advance_to 识别塔罗指令, 由 phase 路径控制下一步
func _advance_to(node_id: String) -> void:
    if current_node != null and current_node.has_exit_effect():
        current_node.on_exit_effect.apply(RunManager.character_stats)
    RunManager.run_state.advance_to(node_id)
    if node_id.begins_with("$"):
        _enter_current_phase()
    else:
        _enter_current_node()


# 沿用 _on_narrative_continue / _on_choice_selected / _on_shop_closed
# 这些都通过 _advance_to 统一跳转

func _on_run_completed() -> void:
    state = State.COMPLETE
    RunManager.end_run()
```

#### 4.2.5 `Global/events.gd` 新增信号

```gdscript
# 塔罗牌相关 (v2 Demo 1.1)
signal tarot_card_revealed(card_id: String, stage_index: int)
signal tarot_ready_to_enter_node(card: TarotCard)
signal tarot_deck_initialized(stage_index: int, card_count: int)
signal tarot_deck_shuffled(stage_index: int)
signal tarot_card_consumed(card_id: String)
signal tarot_manipulation_applied(manipulation_type: String, target_card_id: String)
signal tarot_stage_completed(stage_index: int)
signal tarot_pile_clicked
```

#### 4.2.6 `Core/Effects/effect_stack.gd` (D6 升级)

```gdscript
class_name EffectStack
extends RefCounted

const MAX_RESOLVE_DEPTH := 1000

var _stack: Array = []


func push(effect: BaseEffect, context: Dictionary) -> void:
    if effect == null:
        return
    _stack.push_back({"effect": effect, "context": context.duplicate()})


## v2 D6: 升级为协程, await effect.execute 防止异步 effect 间并发
## 副作用: 调用方必须 await 此函数
func resolve_all() -> void:
    var iterations := 0
    while not _stack.is_empty():
        iterations += 1
        if iterations > MAX_RESOLVE_DEPTH:
            push_warning("[EffectStack] 达到最大结算深度 %d，强制中断" % MAX_RESOLVE_DEPTH)
            _stack.clear()
            return
        var entry = _stack.pop_back()
        if entry.effect:
            await entry.effect.execute(entry.context)


func is_empty() -> bool:
    return _stack.is_empty()

func clear() -> void:
    _stack.clear()

func depth() -> int:
    return _stack.size()
```

**调用方回归测试要点** (P1.5)：
- `Core/Resolver/skill_resolver.gd` 中的 `effect_stack.resolve_all()` 调用加 `await`
- `Battle/battle_controller.gd` 相关调用加 await
- `Battle/player_controller.gd` 中的 effect_stack 调用加 await
- `tests/e2e_combat_loop.gd` / `integration_status.tscn` / `integration_skill_resolve.tscn` 加 await 验证回归通过

#### 4.2.7 `Global/save_manager.gd` (D8 版本检查)

```gdscript
# Global/save_manager.gd
extends Node

const CURRENT_SAVE_VERSION := 2   # v2 新增

# 沿用其余实现

func save_game() -> void:
    var save_data := {
        "save_version": CURRENT_SAVE_VERSION,
        "run_state": RunManager.run_state.export_save(),
        "character_stats": RunManager.character_stats.export_save(),
    }
    # 沿用 JSON 序列化写文件
    _write_json(save_data)


func load_game() -> Dictionary:
    var raw := _load_json()
    if raw.is_empty():
        return {}
    var ver := int(raw.get("save_version", 0))
    if ver < CURRENT_SAVE_VERSION:
        Log.s("[SaveManager] 存档版本不兼容 (actual=%d expected=%d), 删除旧存档" % [ver, CURRENT_SAVE_VERSION], "SYSTEM")
        delete_save()
        return {}
    return raw
```

---

## 5. UI 节点树设计

### 5.1 探索场景改造

`exploration.tscn` 新增塔罗 UI 层：

```
ExplorationManager (Node2D)
├── BackgroundLayer/Background (沿用)
├── NarrativePanel (沿用)
├── ChoicePanel (沿用)
├── ShopPanel (沿用)
├── SettlementPanel (沿用)
├── SystemHUD (沿用)
├── 【新增】 TarotLayer (CanvasLayer, layer=10)
│   ├── TarotPile (TextureButton, 右下角)
│   │   ├── BackTexture (背图)
│   │   └── CountLabel (剩余牌数)
│   ├── TarotRevealedStrip (Control, 右方, 手算坐标)
│   │   └── [TarotRevealedItem x N (动态 add, 不用 VBox 自动布局)]
│   └── TarotRevealAnim (Control, 全屏覆盖, 临时展示翻开动画)
```

### 5.2 坐标与布局

屏幕 1920×1080：

```
   +────────────────────────+    TarotRevealedStrip (x=1700, y=80, w=200, h=770)
   │                        │    │
   │                        │    │ [最早翻的牌 (顶)] - 最离 TarotPile 远 (上)
   │                        │    │ [牌 N-1]
   │                        │    │ [牌 N-2]
   │                        │    │ ...
   │                        │    │ [最新翻的牌 (底)] - 紧贴 TarotPile 上方
   │                        │    │
   │                        │    │ + TarotPile (x=1730, y=850, w=120, h=180)
   │                        │    │ │ ┌────┐
   │                        │    │ │ │背面│  ← phase=AWAITING_TAROT_REVEAL 时闪烁
   │                        │    │ │ │ ?  │
   │                        │    │ │ └────┘
   │                        │    │
   +────────────────────────+────┘
```

### 5.3 "牌堆正上移动一格"动效

`TarotRevealedStrip : Control` 手算坐标，不用 VBoxContainer 自动布局：

```gdscript
class_name TarotRevealedStrip
extends Control

const ITEM_WIDTH := 180
const ITEM_HEIGHT := 280
const ITEM_GAP := 8
const MAX_VISIBLE_Y := 770   # 可视区高度

var items: Array[TarotRevealedItem] = []   # items[0] 最新, items[末] 最早
var scroll_offset: float = 0.0              # 0=滚到最新; 滚轮上拉 > 0 看更早


func add_new_item(card: TarotCard) -> TarotRevealedItem:
    var item: TarotRevealedItem = preload("res://Scenes/Exploration/tarot_revealed_item.tscn").instantiate()
    item.setup(card)
    add_child(item)
    items.push_front(item)   # 新牌在最前(最新, 紧贴 TarotPile 上方)
    _layout_items()
    item.play_entrance_animation()
    return item


func _layout_items() -> void:
    # items[0] (最新) 排在最下(y 接近 strip 底部 = TarotPile 上方);
    # items[1] 往上排(y 减少 = 往屏幕上方推);
    # items 索引越大 y 越小, 离 TarotPile 越远(更早翻的牌在上面)
    var base_y := MAX_VISIBLE_Y - ITEM_HEIGHT   # 最新牌底部 y
    for i in range(items.size()):
        var item := items[i]
        var y := base_y - i * (ITEM_HEIGHT + ITEM_GAP) + scroll_offset
        item.position = Vector2(0, y)
        # 屏外的部分隐藏但仍在容器(供滚轮回看)
        item.visible = (y > -ITEM_HEIGHT and y < MAX_VISIBLE_Y)


func _gui_input(event: InputEvent) -> void:
    if event is InputEventMouseButton:
        if event.button_index == MOUSE_BUTTON_WHEEL_UP:
            scroll_offset = clampf(scroll_offset - 20, 0, _max_scroll())
            _layout_items()
        elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
            scroll_offset = maxf(0.0, scroll_offset - 20)
            _layout_items()


func _max_scroll() -> float:
    var total := float(items.size()) * (ITEM_HEIGHT + ITEM_GAP)
    return maxf(0.0, total - MAX_VISIBLE_Y)


 func clear() -> void:
    for item in items:
        item.queue_free()
    items.clear()
    scroll_offset = 0.0


# TarotRevealedItem.play_entrance_animation() 内部 Tween:
#   从 TarotPile 世界位置 → item.position(base_y), 0.3s
#   同时所有其他 items 的 y 加 (ITEM_HEIGHT + ITEM_GAP) 顶一格
```

**注**：v2 把"卡牌正上移动一格"动效拆成两个同时进行的 Tween：
- 新 item 从 TarotPile 视觉位置飞入到 strip 底（base_y）
- 所有旧 items 的 y 位置 +=（ITEM_HEIGHT + ITEM_GAP）整体上推

具体动画曲线 → P5 prototype 调试确定，本设计文档只锁布局接口契约。

### 5.4 翻牌动画时序（D10 信号驱动）

```
1. 玩家点击 TarotPile 按钮 (_on_pressed)
   → Events.tarot_pile_clicked.emit()

2. ExplorationManager._on_tarot_pile_clicked() (信号回调)
   → if state != AWAITING_TAROT_REVEAL: return
   → await RunManager.reveal_next_tarot()

3. RunManager.reveal_next_tarot() 内部:
   ├ tarot_state.reveal_next(stage)  弹顶 card_id, 推入 deck_consuming
   ├ current_card_id 设定
   ├ if card.on_reveal_effect: apply(character_stats)
   ├ if not card.on_reveal_manipulations.is_empty():
   │     await _execute_tarot_manipulations(card)  # D6 异步, 可能含 choose_one_of_three
   ├ Events.tarot_card_revealed.emit(card.card_id, stage_index)
   └ return card

4. TarotRevealAnim._on_tarot_card_revealed(card_id, stage_index)
   → card = run_config.find_tarot_card_anywhere(card_id)
   → play(card)   # 0.5s 全屏翻牌动画
   → await animation_complete
   → TarotRevealedStrip.add_new_item(card)   # 同时入场到 strip 底
   → await 0.3s (Q-B1 缓冲)
   → Events.tarot_ready_to_enter_node.emit(card)  # D10

5. ExplorationManager._on_tarot_ready_to_enter(card)
   → TarotPile.visible = false
   → RunManager.run_state.advance_to(card.entry_node_id)
   → phase = IN_NODE, current_node_id = entry_node_id
   → _enter_current_node()
```

---

## 6. 核心算法

### 6.1 关内洗牌（含固定首尾 + 顺序约束）

见 §4.1.3 `TarotState._shuffle_with_constraints` 完整实现。

### 6.2 关内推进伪代码

```
新关启动:
  start_stage(deck, run_seed, special_tarot_pool)
  → deck_pending = [end, ...reversed_middle, start]
  → phase = AWAITING_TAROT_REVEAL
  → ExplorationManager 看到 deck_revealed 空 + deck_consuming 空时, 自动 reveal_next_tarot 翻首张 stage_start

玩家点击牌堆:
  RunManager.reveal_next_tarot()
  → card = tarot_state.reveal_next(stage)   # 弹 deck_pending 顶
  → deck_consuming.push_back(card_id); current_card_id = card_id
  → apply on_reveal_effect; await execute on_reveal_manipulations
  → emit tarot_card_revealed
  → (TarotRevealAnim 自管 0.5s 动画 + 0.3s 缓冲)
  → emit tarot_ready_to_enter_node
  → ExplorationManager 进 entry_node_id
  → phase = IN_NODE; current_node_id = entry_node_id

节点链推进:
  节点完成 → _advance_to(node.next_node_id)
  → 若真实节点 id: 继续进节点
  → 若 $tarot_reveal: _handle_tarot_directive
       tarot_state.consume_current()
       current_card_id = "" ; current_node_id = ""
       phase = AWAITING_TAROT_REVEAL
       (下次玩家点击牌堆或自动翻次张)
  → 若 $stage_end: 切下一关
       next_stage = run_config.stages[next_idx]
       tarot_state.start_stage(next_stage, run_seed, run_config.special_tarot_pool)
       phase = AWAITING_TAROT_REVEAL
       (ExplorationManager 看到新关自动翻首张)
  → 若 $run_end: phase = COMPLETE → emit run_completed → end_run
```

### 6.3 操控效果上下文约束

- `delay_card`: 仅可在 on_reveal_manipulations 中出现，**单卡最多 1 次**（ConfiguredEffect 验证阶段做检查）
- `choose_one_of_three`: 仅可作为 on_reveal_manipulations 出现
- `insert_card`: 优先从当前 stage.hidden_cards 查；若未找到，从 run_config.special_tarot_pool 查（移除式）
- `remove_by_tag`: 仅作用于 deck_pending（未翻牌）；不影响 deck_consuming / deck_revealed
- `fetch_by_tag`: 仅作用于 deck_pending；若不足 count 取实际数量；若 0 则 no-op + 警告

---

## 7. 5 种操控效果参数详表（v2 修正）

### 7.1 `insert_card` — 额外加入一张牌

```gdscript
params = {
    "manipulation_type": "insert_card",
    "card_id_to_insert": "hermit_shop",   # 优先 current_stage.hidden_cards 查
                                           # 未找到则查 run_config.special_tarot_pool (移除式)
    "position": "top" | "bottom" | "random",
}
```

实现：
```gdscript
func _do_insert_card(tarot_state: TarotState, run_config: RunConfig) -> void:
    var card_id: String = params.get("card_id_to_insert", "")
    var pos: String = params.get("position", "top")
    var card: TarotCard = null
    var stage := run_config.stages[tarot_state.current_stage_index]
    card = stage.get_card_by_id(card_id)   # 优先本关 hidden_cards
    var from_special := false
    if card == null:
        card = tarot_state.take_special_card(card_id)   # 周目级 special pool, 移除式
        from_special = true
    if card == null:
        push_warning("[insert_card] 未找到 card_id: %s" % card_id)
        return
    match pos:
        "top":
            tarot_state.deck_pending.push_back(card_id)   # 顶在末尾
        "bottom":
            tarot_state.deck_pending.push_front(card_id)
        "random":
            var idx := tarot_state.stage_rng.randi_range(0, tarot_state.deck_pending.size())
            tarot_state.deck_pending.insert(idx, card_id)
    Events.tarot_manipulation_applied.emit("insert_card", card_id)
    Log.s("塔罗操控: 插入牌 %s 于 %s (from_special=%s)" % [card_id, pos, from_special], "TAROT")
```

### 7.2 `delay_card` — 当前牌延后 N 张（v2 加约束）

```gdscript
params = {
    "manipulation_type": "delay_card",
    "delay_by": 3,
}
```

实现：
```gdscript
func _do_delay_card(tarot_state: TarotState) -> void:
    var delay_by: int = int(params.get("delay_by", 1))
    if tarot_state.deck_consuming.is_empty():
        push_warning("[delay_card] deck_consuming 空, 无当前牌可延后")
        return
    var card_id := tarot_state.deck_consuming.pop_back()
    var insert_pos := maxi(0, tarot_state.deck_pending.size() - delay_by)
    tarot_state.deck_pending.insert(insert_pos, card_id)
    tarot_state.current_card_id = ""
    Events.tarot_manipulation_applied.emit("delay_card", card_id)
    Log.s("塔罗操控: 延后牌 %s %d 张" % [card_id, delay_by], "TAROT")

# 约束: 同一 TarotCard.on_reveal_manipulations 中 delay_card 至多 1 次
```

注：delay_card 执行后会清空 current_card_id，意味着这张牌将不会进入它的入口节点（被延后处理）。这是预期行为——delay_card 牌其实是一个"想跳过当下、推后处理"的塔罗牌。如要让延迟效果不影响进入入口节点，应该用别的机制；本期不再扩展。

### 7.3 `remove_by_tag` — 剔除标签所有牌（v2 补字段）

```gdscript
params = {
    "manipulation_type": "remove_by_tag",
    "tag": "battle",
    "scope": "remaining",   # "remaining" = 仅 deck_pending
}
```

实现：
```gdscript
func _do_remove_by_tag(tarot_state: TarotState, run_config: RunConfig) -> void:
    var tag: String = params.get("tag", "")
    var scope: String = params.get("scope", "remaining")
    var stage := run_config.stages[tarot_state.current_stage_index]
    var removed: Array[String] = []
    var i := tarot_state.deck_pending.size() - 1
    while i >= 0:
        var card_id := tarot_state.deck_pending[i]
        var card := stage.get_card_by_id(card_id)
        if card == null:
            card = run_config.find_tarot_card_anywhere(card_id)
        if card and tag in card.tags:
            tarot_state.discarded_in_stage.append(card_id)
            tarot_state.deck_pending.remove_at(i)
            removed.append(card_id)
        i -= 1
    for card_id in removed:
        Events.tarot_manipulation_applied.emit("remove_by_tag", card_id)
    Log.s("塔罗操控: 按 tag=%s 剔除 %d 张" % [tag, removed.size()], "TAROT")
```

### 7.4 `fetch_by_tag` — 找某标签卡置顶（v2 补边界）

```gdscript
params = {
    "manipulation_type": "fetch_by_tag",
    "tag": "shop",
    "count": 1,
}
```

实现：
```gdscript
func _do_fetch_by_tag(tarot_state: TarotState, run_config: RunConfig) -> void:
    var tag: String = params.get("tag", "")
    var count: int = int(params.get("count", 1))
    var stage := run_config.stages[tarot_state.current_stage_index]
    var found: Array[String] = []
    var i := 0
    while i < tarot_state.deck_pending.size() and found.size() < count:
        var card_id := tarot_state.deck_pending[i]
        var card := stage.get_card_by_id(card_id)
        if card == null:
            card = run_config.find_tarot_card_anywhere(card_id)
        if card and tag in card.tags:
            found.append(card_id)
            tarot_state.deck_pending.remove_at(i)
        else:
            i += 1
    if found.is_empty():
        push_warning("[fetch_by_tag] 未在 deck_pending 中找到 tag=%s 的牌" % tag)
        return
    for card_id in found:
        tarot_state.deck_pending.push_back(card_id)   # 置顶(末尾)
    for card_id in found:
        Events.tarot_manipulation_applied.emit("fetch_by_tag", card_id)
    Log.s("塔罗操控: fetch tag=%s 置顶 %d 张" % [tag, found.size()], "TAROT")
```

### 7.5 `choose_one_of_three` — 三选一立即执行

```gdscript
params = {
    "manipulation_type": "choose_one_of_three",
    # 无额外参数
}
```

实现（异步 D6）：
```gdscript
func _do_choose_three(tarot_state: TarotState, run_config: RunConfig, context: Dictionary) -> void:
    var candidates: Array[String] = []
    for i in range(mini(3, tarot_state.deck_pending.size())):
        candidates.append(tarot_state.deck_pending.pop_back())
    if candidates.is_empty():
        push_warning("[choose_one_of_three] deck_pending 空")
        return
    var stage := run_config.stages[tarot_state.current_stage_index]
    var options: Array = []
    for card_id in candidates:
        var card := stage.get_card_by_id(card_id)
        if card == null:
            card = run_config.find_tarot_card_anywhere(card_id)
        if card:
            options.append({
                "id": card_id,
                "label": card.display_name,
                "desc": card.description,
                "enabled": true,
                "payload": card_id,
            })
    var request := {
        "title": "命运抉择",
        "prompt": "选择一张塔罗牌, 其余丢弃",
        "mode": "single",
        "min": 1, "max": 1,
        "cancelable": false,
        "options": options,
    }
    var result: Dictionary = await ChoiceService.request_choice(request)
    if result.get("cancelled", false):
        for card_id in candidates:
            tarot_state.discarded_in_stage.append(card_id)
        return
    var chosen_id: String = result.get("payloads", [""])[0]
    tarot_state.deck_pending.push_back(chosen_id)   # 选中的留在顶,等下次翻牌时进入
    for card_id in candidates:
        if card_id != chosen_id:
            tarot_state.discarded_in_stage.append(card_id)
    Events.tarot_manipulation_applied.emit("choose_one_of_three", chosen_id)
    Log.s("塔罗操控: 三选一 选定 %s, 其余 %d 张丢弃" % [chosen_id, candidates.size() - 1], "TAROT")
```

---

## 8. RunConfig 数据化迁移

### 8.1 旧硬编码结构对照

将原 `_build_test_run_config()` 10 节点重组为 3 关 × ~3-5 张塔罗牌：

#### Stage 1 / 荒芜村庄入口

```
stage_id: "demo_stage1"
display_name: "荒芜村庄入口"

TarotCard / 魔术师 (is_stage_start)
  card_id: "stage1_magician"
  display_name: "魔术师"
  art_texture: Art/Tarot/1_magician.png
  major_arcana_index: 1
  entry_node_id: "prologue"
  tags: ["narrative","tutorial"]
  node_pool:
    - NarrativeNode(id="prologue", next="villager_event")
    - ChoiceNode(id="villager_event", next="battle_1")
    - BattleNode(id="battle_1", battle_config=villager_battle.tres,
                 victory_next="$tarot_reveal", defeat_next="")

TarotCard / 战车
  card_id: "stage1_chariot"
  entry_node_id: "rune_event"
  tags: ["choice","battle"]
  node_pool:
    - ChoiceNode(id="rune_event", options=[研究/忽略])
    - BattleNode(id="battle_2", battle_config=villager_deepone_battle.tres,
                 victory_next="$tarot_reveal", defeat_next="")

TarotCard / 力量 (is_stage_end, 由 Q-A2-2 自定)
  card_id: "stage1_strength"
  entry_node_id: "elite_battle"
  tags: ["battle","elite"]
  node_pool:
    - BattleNode(id="elite_battle", battle_config=elite_priest_battle.tres,
                 victory_next="$stage_end", defeat_next="")
```

#### Stage 2 / 神秘祭坛（略，同结构）

#### Stage 3 / 古神低语

```
TarotCard / 世界 (is_stage_end)
  card_id: "stage3_world"
  entry_node_id: "boss_tentacle"
  tags: ["battle","boss","final"]
  node_pool:
    - BattleNode(id="boss_tentacle", battle_config=boss_tentacle.tres,
                 victory_next="settlement", defeat_next="")
    - SettlementNode(id="settlement", next="$run_end")
```

### 8.2 周目级 special_tarot_pool 示例

```
RunConfig.special_tarot_pool = [
    TarotCard(card_id="special_hermit_shop", display_name="隐士的指引",
              tags=["shop"], entry_node_id="hermit_shop_node",
              art_texture=Art/Tarot/9_hermit.png, major_arcana_index: 9,
              node_pool=[ShopNode(id="hermit_shop_node", shop_data=...,
                                  next="$tarot_reveal")]),
    TarotCard(card_id="special_fortune_wheel", display_name="命运之轮",
              tags=["event"], ...),
]
```

### 8.3 文件落盘

```
Data/
├── Runs/
│   └── demo_run.tres                          # RunConfig .tres
├── Decks/
│   ├── demo_stage1_deck.tres                  # TarotDeck .tres (cards 引用 Tarot .tres)
│   ├── demo_stage2_deck.tres
│   └── demo_stage3_deck.tres
├── Tarots/
│   ├── Stage1/
│   │   ├── stage1_magician.tres               # TarotCard .tres
│   │   ├── stage1_chariot.tres
│   │   ├── stage1_strength.tres
│   │   └── stage1_hidden_shop.tres            # hidden_cards (本关内可被 insert_card 插入)
│   ├── Stage2/ ...
│   ├── Stage3/ ...
│   └── Special/                               # 周目级共享特殊塔罗牌
│       ├── special_hermit_shop.tres
│       ├── special_fortune_wheel.tres
│       └── ...
└── (Battles/Cards/Enemies/Skills/Statuses 既有不变)
```

### 8.4 `RunManager.gd` 改造

```gdscript
const DEMO_RUN_CONFIG := preload("res://Data/Runs/demo_run.tres")

func _build_test_run_config() -> RunConfig:
    return DEMO_RUN_CONFIG   # v2: 1 行替代 113 行
```

迁移期间保留 `_build_test_run_config` 名字以兼容 `load_saved_run()` 现有调用。

---

## 9. 存档 Schema（v2 D8）

### 9.1 字段

```json
{
  "save_version": 2,
  "run_state": {
    "phase": 1,
    "current_node_id": "...",
    "visited_node_ids": [...],
    "run_seed": 12345,
    "run_config_id": "demo_run",
    "tarot_state": {
      "current_stage_index": 1,
      "deck_pending": ["stage2_chariot", "stage2_hanged", ...],
      "deck_consuming": ["stage2_magician"],
      "deck_revealed": ["stage1_..."],
      "discarded_in_stage": [],
      "current_card_id": "stage2_magician",
      "special_tarot_pool_ids": ["special_hermit_shop", ...]
    }
  },
  "character_stats": {...}
}
```

### 9.2 向后兼容（D8 决策）

不做数据迁移。`SaveManager` 加常量 `CURRENT_SAVE_VERSION = 2`；`load_game()` 若 `save_version` 字段缺失或小于 2，直接删档返回空。

```gdscript
func load_game() -> Dictionary:
    var raw := _load_json()
    if raw.is_empty():
        return {}
    var ver := int(raw.get("save_version", 0))
    if ver < CURRENT_SAVE_VERSION:
        Log.s("[SaveManager] 存档版本不兼容 (actual=%d expected=%d), 删除旧存档" % [ver, CURRENT_SAVE_VERSION], "SYSTEM")
        delete_save()
        return {}
    return raw
```

`RunManager.load_saved_run()` 也再做一次保险检查（双重保险）。

---

## 10. 实施阶段拆分（v2 调整）

| Phase | 目标 | 依赖 | 产出 | 验证 |
|---|---|---|---|---|
| **P1** | 数据类定义 | - | `tarot_card.gd` / `tarot_deck.gd` / `tarot_state.gd` 三文件 + 单测 | tests/test_tarot_state.tscn 通过 |
| **P1.5** ⚡ | EffectStack 异步化 (D6) | - | `effect_stack.gd.resolve_all()` 加 await + 所有调用方补 await | 现有 e2e_combat_loop / integration_* 全部回归通过 |
| **P2** | 周目配置数据化 | P1 | `Data/Runs/demo_run.tres` + `Data/Decks/*.tres` + `Data/Tarots/**/*.tres`; 旧 `_build_test_run_config` 改为预加载 .tres | headless 启动跑通原 10 节点流程 |
| **P3** | 流程引擎改造 (D7, D9, D10) | P1, P2 | `RunState` 重写 + `RunConfig.get_node_by_id` 不 fallback + `ExplorationManager` 信号驱动 | tests/e2e_tarot_flow_basic.tscn: 最小 deck 通过 |
| **P4** | 操控效果 (并行 P5) | P1, P1.5 | `tarot_manipulation_effect.gd` 5 种分支 + 单测 | 各分支单测通过 |
| **P5** | UI 层 (并行 P4) | P3 | `TarotLayer` / `TarotPile` / `TarotRevealedStrip` / `TarotRevealAnim` + 翻牌动画 | 视觉走通,玩家可点击翻牌 + 滚轮浏览 |
| **P6** | 存档改造 (D8) | P1, P3 (schema 已在 P1 冻结 spec) | `RunState.export_save/load_from_save` 扩展 + `SaveManager.save_version` | tests/test_save_load_tarot.tscn |
| **P7** | 集成测试 | P3-P6 全部完成 | tests/e2e_tarot_full_run.tscn | 完整三关流程 + 控制 5 种操控各覆盖一次 + 存档回归 |

依赖图：
```
P1     P1.5
  │      │
  ▼      ▼
  P2   (独立)
  │
  ▼
  P3 ←─ P1, P2
  │
  ├─→ P4 (并行)
  ├─→ P5 (并行)
  │
  ▼
  P6 ←─ P1 schema, P3
  │
  ▼
  P7 ←─ 全部
```

每阶段测试遵循 `tests/` 现有模式（godot --headless）+ `lsp_diagnostics` 清洁。

---

## 11. 测试方案

### 11.1 单元测试
- `tests/test_tarot_state.tscn` — TarotState.start_stage / reveal_next / consume_current / 5 种操控各分支
- `tests/test_tarot_deck_shuffle.tscn` — 首尾固定 + 顺序约束 + 拒绝采样路径 + 退化拓扑路径
- `tests/test_tarot_manipulation.tscn` — TarotManipulationEffect 各 manipulation_type

### 11.2 集成测试
- `tests/e2e_tarot_flow_basic.tscn` (P3) — 最小 deck (魔术师 + 一张叙事 + 末张) 翻牌流程
- `tests/e2e_save_load_tarot.tscn` (P6) — 存档→读档塔罗状态恢复
- `tests/e2e_tarot_full_run.tscn` (P7) — 3 关完整流程

### 11.3 回归测试（P1.5）
- 现有 `tests/e2e_combat_loop.gd` / `integration_status.tscn` / `integration_skill_resolve.tscn` 全部通过（D6 await 升级）

### 11.4 LSP/编译诊断
- 每次修改文件后跑 `lsp_diagnostics` 无 error

---

## 12. 风险点与缓解

| 编号 | 风险 | 缓解 |
|---|---|---|
| R1 | 一关的魔术师(开始)与关末牌每张不同的 entry_node_id，导致 .tres 文件冗余爆炸 | 设计原则：所有关的魔术师共用 1_magician.png 美术，但 .tres 实例独立。可接受 |
| R2 | 顺序约束 `order_constraints` 的拓扑算法实现复杂 | 退化策略：100 次 Fisher-Yates 随机洗，通过测试；不通过再退化用原顺序 |
| R3 | 战斗节点失败路径 `defeat_next_node = ""` 与 `$run_end` / `$tarot_reveal` 语义重叠 | 明确化：BattleNode.defeat_next_node 空字符串 = 周目失败（Events.run_failed）；非空时填节点 id（可以是 `$tarot_reveal` 表示"失败也消化这张牌") |
| R4 ✅ | ~~EffectStack 复用时塔罗 effect 异步~~ | **D6 已决策：resolve_all 升级为协程** |
| R5 ✅ | ~~RunState._handle_tarot_directive 与 current_node_id="" 语义冲突~~ | **D7 已决策：引入 enum Phase** |
| R6 | 翻牌动画 0.5s 期间玩家进行其他交互 | D10 信号驱动：动画期间 TarotPile.visible=false（禁用），节点面板 hold。完了通过 tarot_ready_to_enter_node 触发进入 |
| R7 | 22 张美术对应 22 个大阿尔卡那原型，但每关"魔术师开场/关末牌"是单关内行为，多关时如何复用？ | 每关独立 deck，关内"魔术师/末张"是同一张美术但每关独立的 .tres 实例 |
| R8 (新) ✅ | 存档 schema 升级版本管理 | **D8 已决策：CURRENT_SAVE_VERSION, 旧版检测即删** |
| R9 (新) ✅ | RunConfig.nodes 字段兼容策略导致双源查询 | **D9 已决策：nodes 标记 DEPRECATED, get_node_by_id 不 fallback** |
| R10 (新) | TarotRevealedStrip "牌堆正上移动一格"动效与 VBoxContainer 自动布局冲突 | §5.3 已决定改用 Control 手算坐标，放 P5 prototype 调试 |
| R11 (新) | EconEffect 等战斗 effect 若误读 context 的 tarot_state 字段可能产生副作用 | context 字段命名约定：仅 tarot 操控效果读 `tarot_state`；战斗 effect 不读此 key；两类 effect 不互混 |

---

## 13. 文档变更预告

实施结束后更新：
- `Docs/PROJECT_STATUS.md` §10 第 1 项"周目配置硬编码"勾掉
- `Docs/PROJECT_STATUS.md` §2.2 探索流程描述补塔罗环节
- 若 `Docs/状态效果参数总表.md` 需补塔罗操控效果参数表

---

## 附录 A: RunConfig.nodes 字段保留策略（D9）

旧字段 `nodes` 标记为 **DEPRECATED**：
- 数据迁移工具重写 `nodes → stages` 时，把旧 nodes 数组的节点重组到 stages 内的 TarotCard.node_pool 中
- 运行时 `RunConfig.get_node_by_id()` **只在 stages 内查**，绝不 fallback
- `RunConfig.nodes` 字段空数组保留是为了让旧 .tres 文件加载不报错（字段存在但空）

未来版本（Demo 1.2+）可彻底删除 `nodes` 字段。

---

## 附录 B: 完整调用示例 — 玩家点击牌堆

见 §5.4 翻牌动画时序图。

---

## 附录 C: v1 → v2 修订总览

✅ 接受自评 6 项硬伤修订：
- D6: EffectStack.resolve_all 升级为协程并 await
- D7: RunState 引入 enum Phase
- D8: 存档 schema 加 save_version, 旧版即删
- D9: RunConfig.nodes 标记 DEPRECATED, 不参与运行时查询
- D10: 翻牌动画 Events 信号驱动
- P1.5 新增阶段: EffectStack 异步化回归测试

✅ 采纳用户 4 项拍板：
- Q-A2-2: 关末牌关卡自定 is_stage_end
- Q-B1: 翻牌动画后自动进节点（0.3s 缓冲）
- Q-C1: choose_one_of_three 阻塞 await
- Q-D2-3: special_tarot_pool 周目级共享 + 移除式

✅ 5 项小修订（来自自评 §3）：
- TarotDeck 加 hidden_cards 字段
- TarotState 加 discarded_in_stage 字段
- delay_card 单卡最多 1 次
- choose_one_of_three 限定 on_reveal 上下文
- TarotRevealedStrip 改用 Control 手算坐标（不用 VBox 自动布局）

阻塞项尽除。可进入 P1 实施。