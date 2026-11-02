# 塔罗牌驱动的探索推进 — 设计方案

> **项目**：WvsC（法师大战克苏鲁）
> **类型**：架构演进设计文档
> **作者**：Sisyphus
> **日期**：2026-08-12
> **状态**：待评审 → 待用户确认 → 实施
> **范围**：周目流程从"扁平节点串"演进为"塔罗牌组驱动的多关卡节点图"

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
- **数据化**：周目配置迁移到 `Data/Runs/demo_run.tres`，关卡塔罗牌组在 `Data/Decks/*.tres`，22 张牌定义在 `Data/Tarots/*.tres`

### 1.3 不在本期范围
- 塔罗牌的"占卜含义"/"吉凶预兆"等机制（仅作节点入口载体 + 操控对象）
- 多周目并存切换
- 同一关的塔罗牌组动态分支只在 5 种操控效果内体现，不在节点图层面做非线性分支
- 0-21 塔罗牌外的"自定义塔罗牌"暂不开放（架构允许后续扩展）

---

## 2. 名词与符号约定

| 术语 | 定义 |
|---|---|
| **周目（Run）** | 一局完整游戏 = 一个剧本，对应一个 `RunConfig` |
| **关（Stage）** | 周目下的一章，对应一副 `TarotDeck`，关末翻出"世界"牌结束 |
| **塔罗牌（TarotCard）** | 关内的流程单元，持有一个入口节点 `entry_node_id`，节点链组末回到牌堆 |
| **节点组** | 一张塔罗牌背后的一组 `ExploreNodeBase`，组内通过 `next_node_id` 串联 |
| **牌堆（Deck）** | 该关未翻的塔罗牌序列（线性列表，顶在末尾），参考 `RunState.tarot_deck_pending` |
| **翻开队列（RevealedStrip）** | 已翻过的塔罗牌（用于右方 UI 分列展示） |
| **`$tarot_reveal`** | 组末节点的 `next_node_id` 约定特殊值，表示"组结束，回到塔罗堆翻下一张" |
| **`$stage_end`** | 末张塔罗牌（世界）绑定的组末节点的 `next_node_id` 约定特殊值，表示"关结束，进入下一关" |
| **`$run_end`** | 末关末张牌组末节点的 `next_node_id` 约定特殊值，表示"周目结束，触发结算" |

特殊串使用 `$` 前缀避免与用户定义的节点 id 冲突。

---

## 3. 系统架构

### 3.1 数据流总览

```
┌──────────────────────────────────────────────────────────────────┐
│                       周目（RunConfig .tres）                     │
│  character_data / starting_gold / stages: Array[TarotDeck]         │
└────────────────────────────┬─────────────────────────────────────┘
                             │
                ┌────────────┴───────────┐
                │                         │
                ▼                         ▼
       ┌─────────────────┐       ┌─────────────────┐
       │  关 1 (TarotDeck)│  ...   │  关 K (TarotDeck)│
       │  cards: Array    │       │                 │
       │  [TarotCard]     │       │                 │
       └────────┬────────┘       └─────────────────┘
                │
                ▼ (运行时洗牌后)
       ┌────────────────────────────────────────┐
       │  TarotState (run_state.tarot_state)     │
       │  deck_pending: [card_id, ...]  ←  顶    │
       │  deck_revealed: [card_id, ...]         │
       │  current_card_id: "..."                 │
       │  current_card_node_id: "..."            │
       └────────┬───────────────────────────────┘
                │
                ▼ (玩家点击牌堆)
        翻一张牌 → 选 entry_node_id → ExplorationManager 进入
                │
                ▼ (节点链推进，遇到 $tarot_reveal 回)
        再次等待玩家翻牌
                ▼ (末张"世界"对应节点完成，$stage_end)
        推进到下一关 / 周目结束
```

### 3.2 关键决策（已与用户确认）

| 编号 | 决策 | 理由 |
|---|---|---|
| D1 | 组末用 `next_node_id = "$tarot_reveal"` 等约定特殊串表达"回到塔罗流程" | 最小改动，Continue with existing `next_node_id` 寻路机制；约定串前缀 `$` 区分 |
| D2 | 塔罗管理并入 `RunManager` + `RunState`，新增子模块 `TarotState`，不新建 autoload 单例 | 全局单例已经够多（`Events`/`RunManager`/`SaveManager`/`Log`/`BattleAPI`/`ChoiceService`），塔罗状态本质是周目流程状态的一部分 |
| D3 | 战斗节点（BOSS/精英）与叙事节点平权，由塔罗牌承载 | "世界"末张天然对应关末 BOSS，一张牌绑一个 BattleNode 即可 |
| D4 | 翻牌动画阻塞主流程 0.5s，玩家再点击/自动进入节点 | 仪式感优先；动画用 `await` + Tween |
| D5 | 翻下一张塔罗牌由玩家手动点击牌堆触发（除非首次自动翻"魔术师"）| 节奏可控 |

---

## 4. 类设计

### 4.1 新增类

#### 4.1.1 `CustomResources/tarot_card.gd`

```
class_name TarotCard
extends Resource

# -------------------------
# 身份
# -------------------------
@export var card_id: String = ""           # 塔罗牌类型 id，如 "magicort", "world"
@export var display_name: String = ""       # UI 显示名，如"魔术师"
@export var major_arcana_index: int = -1    # 0-21，对应大阿尔卡那编号
@export var description: String = ""         # 翻牌后面板上的描述文本

# -------------------------
# 视觉
# -------------------------
@export var art_texture: Texture2D          # 正面图（Data/Art/Tarot/*.png 引用）
@export var back_texture: Texture2D         # 背面图（统一背面，可空用默认）

# -------------------------
# 流程
# -------------------------
## 入口节点 ID — 翻牌后跳转到的第一个节点
## 节点在 RunConfig.nodes 中查找
@export var entry_node_id: String = ""
## 是否是本关最后一张牌（"世界"为 true）
@export var is_stage_end: bool = false
## 是否是本关第一张牌（"魔术师"为 true，进关自动翻）
@export var is_stage_start: bool = false

# -------------------------
# 标签（用于 5 种操控效果筛选）
# -------------------------
## 此牌的标签（如 "battle", "shop", "narrative" — 与 entry 节点类型相关）
@export var tags: PackedStringArray = PackedStringArray()

# -------------------------
# 翻开入口效果（可选，进入入口节点前执行的 StatEffect）
# -------------------------
## 翻开此牌时，在进入入口节点前对 CharacterStats 应用的 StatEffect
## 典型用法：战斗牌进入时设临时 flag, 叙事牌进入时给金币等
@export var on_reveal_effect: StatEffect = null

# -------------------------
# 翻开时的牌堆操控效果（可选，进入节点前压入 EffectStack）
# -------------------------
## 翻开此牌时立刻执行的塔罗操控 ConfiguredEffect 数组
## 例：隐士牌 = [insert_card(hermit_shop_card)]
## 例：命运之轮 = [skip_next_n(1)]
@export var on_reveal_manipulations: Array[ConfiguredEffect] = []
```

#### 4.1.2 `CustomResources/tarot_deck.gd` — 关卡塔罗牌组

```
class_name TarotDeck
extends Resource

# -------------------------
# 身份
# -------------------------
@export var deck_id: String = ""           # 如 "demo_stage1"
@export var display_name: String = ""       # 如"荒芜村庄"
@export var description: String = ""

# -------------------------
# 牌池（顺序索引 → TarotCard 引用）
# -------------------------
## 所有候选塔罗牌（未洗前固定顺序）
## 第一张必须 is_stage_start=true；最后一张必须 is_stage_end=true
## 未设置 is_stage_start/end 的牌会被随机洗到中间
@export var cards: Array[TarotCard] = []

# -------------------------
# 顺序锚点（洗牌时的硬约束）
# -------------------------
## 在两张牌之间保持相对顺序的约束列表
## 形式: [{before: "card_id_a", after: "card_id_b"}, ...]
## 满足所有约束的洗牌算法在 §6.4 实现
@export var order_constraints: Array[Dictionary] = []

# -------------------------
# 关末结算
# -------------------------
## 关末自动执行的 StatEffect（如恢复一定 HP、清当前关 buff）
@export var stage_complete_effect: StatEffect = null
```

#### 4.1.3 `Core/Tarot/tarot_state.gd` — 运行时塔罗状态

```
class_name TarotState
extends RefCounted

# -------------------------
# 当前关
# -------------------------
var current_stage_index: int = 0

# -------------------------
# 牌堆
# -------------------------
## 牌堆中未翻的牌（塔罗牌 id 序列，顶在数组末尾）
var deck_pending: Array[String] = []
## 已翻开未"消化"的牌（正在进行的入口节点链尚未结束）
var deck_consuming: Array[String] = []
## 已翻完的牌历史（最早翻的在数组开头）
var deck_revealed: Array[String] = []

# -------------------------
# 当前位置
# -------------------------
## 当前正在经历的塔罗牌 id（ Consuming 状态中的顶）
var current_card_id: String = ""
## 当前塔罗牌组内正在的节点 id（depth into card）
var current_node_id: String = ""

# -------------------------
# RNG
# -------------------------
var stage_rng: RandomNumberGenerator = null


# =========================================================
# 接口
# =========================================================

## 初始化下一关（洗牌）
func start_stage(deck: TarotDeck, run_seed: int) -> void: ...

## 翻开下一张牌（玩家手动触发）
## 返回 TarotCard，若 deck_pending 为空返回 null
func reveal_next() -> TarotCard: ...

## 标记当前牌消化完毕（组末节点完成时）
func consume_current() -> void: ...

## 关是否结束（已翻完且无 consuming）
func is_stage_complete() -> bool: ...

## 当前关剩余牌数
func get_pending_count() -> int: ...

## 存档
func export_save() -> Dictionary: ...
func load_from_save(data: Dictionary, run_config: RunConfig) -> void: ...
```

#### 4.1.4 `Core/Effects/tarot_manipulation_effect.gd` — 5 种操控效果

继承 `BaseEffect`，按 `params.manipulation_type` 分支：

```
class_name TarotManipulationEffect
extends BaseEffect

# params 结构:
# {
#   "manipulation_type": "insert_card" | "delay_card" | "remove_by_tag" | "fetch_by_tag" | "choose_one_of_three",
#   ...
# }

func execute(context: Dictionary) -> void:
    var tarot_state: TarotState = context.get("tarot_state")
    var manipulation: String = params.get("manipulation_type", "")
    match manipulation:
        "insert_card":       _do_insert_card(tarot_state)
        "delay_card":        _do_delay_card(tarot_state)
        "remove_by_tag":     _do_remove_by_tag(tarot_state)
        "fetch_by_tag":      _do_fetch_by_tag(tarot_state)
        "choose_one_of_three": _do_choose_three(tarot_state, context)
        _: push_warning(...)
```

5 种操控参数详见 §7。

#### 4.1.5 新增 ExploreNodeBase 子类（**无**）

D1 决策下，不新增 `TarotRevealNode`。组末节点用 `next_node_id = "$tarot_reveal"` 表达"回到塔罗堆"，由 `ExplorationManager` 统一识别。

### 4.2 修改类

#### 4.2.1 `CustomResources/run_config.gd`

```
@export var run_id: String = ""
@export var display_name: String = ""
@export var character_data: CharacterData = null
@export var starting_gold: int = 0
@export var max_deck_size: int = 108

# ---------- 【新增】 ----------
## 多关塔罗牌组（替代原有 nodes 字段）
## 兼容性策略：nodes 字段保留供 OLD 周目迁移，但 demo_run 不再用
@export var stages: Array[TarotDeck] = []

# ---------- 【保留】 nodes 为了向后兼容 ----------
@export var nodes: Array[ExploreNodeBase] = []

# ---------- 【辅助】 ----------
## 按 id 查 stage
func get_stage_by_id(stage_id: String) -> TarotDeck: ...
## 给定 stage_id 和 tarot_card_id，查 TarotCard
func get_tarot_card(stage_id: String, card_id: String) -> TarotCard: ...
## 给定节点 id，在所有 stage 的所有 card 关联的节点里查
func get_node_by_id(node_id: String) -> ExploreNodeBase: ...
## 起始 stage id
@export var start_stage_id: String = ""
func get_start_stage() -> TarotDeck: ...
```

#### 4.2.2 `Core/Run/run_state.gd`

```
# 已有字段沿用
var run_config: RunConfig = null
var run_seed: int = 0
var rng: RandomNumberGenerator = null

# 已有 visited_node_ids 沿用，记录"节点级"访问
var visited_node_ids: Array[String] = []

# ---------- 【新增】 ----------
var tarot_state: TarotState = null

# ---------- 【修改】 init ----------
func init(config: RunConfig) -> void:
    run_config = config
    run_seed = config.run_id.hash() if not config.run_id.is_empty() else randi()
    rng = RandomNumberGenerator.new()
    rng.seed = run_seed
    # 自动启动第一关
    tarot_state = TarotState.new()
    var first_stage := config.get_start_stage()
    tarot_state.start_stage(first_stage, run_seed)
    # current_node_id 在第一张牌翻开前为空字符串
    current_node_id = ""

# ---------- 【修改】 advance_to ----------
# 节点推进：调用者给出节点 id，run_state 内部判断是否 tarot 特殊串
func advance_to(node_id: String) -> void:
    if node_id.begins_with("$"):
        _handle_tarot_directive(node_id)
        return
    visited_node_ids.append(current_node_id) if not current_node_id.is_empty() else []
    current_node_id = node_id
    tarot_state.current_node_id = node_id

func _handle_tarot_directive(d: String) -> void:
    match d:
        "$tarot_reveal":
            tarot_state.consume_current()
            # 不直接翻牌，等待玩家点击 — 仅清状态
            tarot_state.current_node_id = ""
            tarot_state.current_card_id = ""
        "$stage_end":
            tarot_state.current_stage_index += 1
            tarot_state.start_stage(run_config.stages[tarot_state.current_stage_index], run_seed)
        "$run_end":
            current_node_id = ""  # 周目结束
        _: push_warning("Unknown tarot directive: " + d)

# ---------- 【修改】 存档 ----------
func export_save() -> Dictionary:
    return {
        "current_node_id": current_node_id,
        "visited_node_ids": visited_node_ids,
        "run_seed": run_seed,
        "run_config_id": run_config.run_id if run_config else "",
        "tarot_state": tarot_state.export_save() if tarot_state else {},
    }

func load_from_save(save_data: Dictionary) -> void:
    current_node_id = save_data.get("current_node_id", "")
    visited_node_ids.clear()
    for id in save_data.get("visited_node_ids", []):
        visited_node_ids.append(str(id))
    run_seed = save_data.get("run_seed", 0)
    rng = RandomNumberGenerator.new()
    rng.seed = run_seed
    tarot_state = TarotState.new()
    tarot_state.load_from_save(save_data.get("tarot_state", {}), run_config)
```

#### 4.2.3 `Global/run_manager.gd`

- 移除 `_build_test_run_config()` 的代码硬构造，改为 `load("res://Data/Runs/demo_run.tres")`
- 新增 `reveal_next_tarot()` 公开接口（UI 点击牌堆时调用）：
  ```
  func reveal_next_tarot() -> TarotCard:
      if run_state == null or run_state.tarot_state == null:
          return null
      var card := run_state.tarot_state.reveal_next()
      if card == null:
          return null
      # 触发 on_reveal_effect
      if card.on_reveal_effect:
          card.on_reveal_effect.apply(character_stats)
      # 触发 on_reveal_manipulations（压入 EffectStack）
      if not card.on_reveal_manipulations.is_empty():
          _execute_tarot_manipulations(card, run_state.tarot_state)
      Events.tarot_card_revealed.emit(card.card_id, current_stage_index())
      # 翻牌动画后，由 UI 回调进入 entry_node_id
      return card
  ```

- 新增 `get_current_tarot_card() / get_pending_deck_count() / get_revealed_deck_cards()` — UI 查询接口
- `start_battle(node)` 沿用，但读取入口路径变为：塔罗牌的 entry_node_id 找到 BattleNode

#### 4.2.4 `Scenes/Exploration/exploration_manager.gd`

- `_enter_current_node()` 中识别 `node_id` 为塔罗牌组末标记：
  - 组末节点 `$tarot_reveal` → 触发"等待玩家翻牌"状态
  - `$stage_end` → 切下一关
  - `$run_end` → `run_completed.emit()`
- 增加状态 `State.IN_TAROT_REVEAL_WAIT`（等待玩家点牌堆翻牌）
- `_enter_current_node()` 改造：
  1. 若 `run_state.current_node_id == ""` 且 `tarot_state.current_card_id == ""` 且 `tarot_state.deck_pending` 不空：进入 `IN_TAROT_REVEAL_WAIT`，显示"点击牌堆翻牌"
  2. 若 `tarot_state.current_card_id` 非空 → `tarot_state.current_node_id == ""` 则翻牌完成，应自动跳到 `entry_node_id`
  3. 普通节点 id 直接处理

#### 4.2.5 `Global/events.gd` 新增信号

```
# 塔罗牌相关 (Demo 1.1)
signal tarot_card_revealed(card_id: String, stage_index: int)        # 翻开一张牌
signal tarot_deck_initialized(stage_index: int, card_count: int)     # 关塔罗牌组初始化
signal tarot_deck_shuffled(stage_index: int)                          # 洗牌完成
signal tarot_card_consumed(card_id: String)                           # 当前牌消化完成（组末）
signal tarot_manipulation_applied(manipulation_type: String, target_card_id: String)
signal tarot_stage_completed(stage_index: int)
signal tarot_pile_clicked                                             # UI → RunManager.reveal_next_tarot()
```

#### 4.2.6 `Core/Effects/effect_base.gd`

不动接口；约定 `context` 字典新增字段：
- `tarot_state: TarotState` — 操控效果读写牌堆
- `run_config: RunConfig` — 查塔罗牌定义
- `source_card_id: String` — 触发此操控的塔罗牌（用于日志）

---

## 5. UI 节点树设计

### 5.1 探索场景改造

`exploration.tscn` 新增塔罗 UI 层：

```
ExplorationManager (Node2D)
├── BackgroundLayer/Background
├── NarrativePanel
├── ChoicePanel
├── ShopPanel
├── SettlementPanel
├── SystemHUD
├── 【新增】 TarotLayer (CanvasLayer, layer=10)
│   ├── TarotPile (TextureButton, 右下角)
│   │   ├── BackTexture (背图)
│   │   └── CountLabel (剩余牌数)
│   └── TarotRevealedStrip (VBoxContainer, 右方一列)
│       └── ScrollContainer
│           └── VBoxContainer (内容)
│               └── [TarotRevealedItem x N]
└── 【新增】 TarotRevealAnim (Control, 全屏覆盖, 临时展示翻开动画)
```

### 5.2 坐标与布局

屏幕 1920×1080：

```
                                 TarotRevealedStrip (x=1700, y=80,
                                 w=200, h=900, 可滚动)
   +────────────────────────+    │
   │                        │    │ [牌21 顶]
   │                        │    │
   │                        │    │ [牌13]
   │                        │    │
   │                        │    │ [牌07]
   │                        │    │ [牌01 底=最新]
   │                        │    │
   │                        │    │
   │                        │    │
   │                        │    │
   │                        │    │ + TarotPile (x=1730, y=850,
   │                        │    │ │ w=120, h=180, button)
   │                        │    │ │ ┌────┐
   │                        │    │ │ │背面│
   │                        │    │ │ │ ?  │
   │                        │    │ │ └────┘
   │                        │    │
   +────────────────────────+────┘
```

**翻牌动画时序**（D4 决策）：
1. 玩家点击 `TarotPile` (按钮)
2. → `Events.tarot_pile_clicked.emit()`
3. → `RunManager.reveal_next_tarot()` 内部：
   a. `tarot_state.reveal_next()` 弹出 `deck_pending` 顶
   b. `card.on_reveal_effect.apply()`
   c. `card.on_reveal_manipulations` 压栈 `EffectStack`，resolve
   d. `Events.tarot_card_revealed.emit(card_id, stage_index)`
4. → `TarotRevealAnim` 全屏播放翻牌动画 0.5s（Tween + 翻面纹理交换）
5. → 动画结束后，`tarot_state.current_node_id = card.entry_node_id`
6. → 自动获取 `card.entry_node_id` 找到节点，调用 `ExplorationManager._enter_current_node()`
7. → 同时把此牌加到 `TarotRevealedStrip`（牌堆正上"移动一格"动效）

### 5.3 牌堆正上"移动一格"动效

`TarotRevealedStrip` 是个 `VBoxContainer` + `ScrollContainer`：
- 新翻的牌插在最底（即 strip 最末位置，紧贴 TarotPile 上方）
- 旧行为旧牌被推到上方数组的开头
- 满屏时顶部移出屏幕（仍存在 container 中，ScrollContainer 支持滚轮浏览）
- 牌之间间距 = 卡牌尺寸 + padding（约 4-8 像素）

实施细节：`TarotRevealedStrip` 持一个 `items: Array[TarotRevealedItem]`，新 item `add_child` 到底，Tween 入场动画由 item 自管。

---

## 6. 核心算法

### 6.1 关内洗牌（带固定首尾 + 顺序约束）

`TarotDeck.shuffle_with_constraints(rng)` 算法：

```
1. 找到 is_stage_start=true 的牌 index0，固定首位（多张报错）
2. 找到 is_stage_end=true 的牌 indexN，固定末位（多张报错）
3. 其余牌进入 middle_pool
4. 检查 order_constraints：仅涉及 middle_pool 的约束有效；涉 anchor 的报错
5. 用拓扑排序 + Fisher–Yates 随机洗牌：
   a. 把 middle_pool 的牌做 K 次随机洗牌（K=100，普通 Fisher-Yates）
   b. 每次洗后检查是否满足所有 order_constraints，满足则通过
   c. 若 K 次未通过，退化为拓扑排序（保证正确性）
6. 返回 [index0] + middle_pool_shuffled + [indexN]
```

### 6.2 翻牌入口节点跳转

```
RunManager.reveal_next_tarot():
    card = tarot_state.reveal_next()    # 弹 deck_pending 顶
    if card == null: return null
    tarot_state.current_card_id = card.card_id

    # 翻牌前效果（StatEffect 帧）
    if card.on_reveal_effect:
        card.on_reveal_effect.apply(character_stats)
    # 翻牌前操控（EffectStack 帧）
    if not card.on_reveal_manipulations.is_empty():
        context = {"tarot_state": tarot_state, "run_config": run_config,
                   "source_card_id": card.card_id, ...}
        for ce in card.on_reveal_manipulations:
            effect = ce.effect_script_path 实例化
            effect.setup(ce.params)
            effect_stack.push(effect, context)
        effect_stack.resolve_all()

    Events.tarot_card_revealed.emit(card.card_id, tarot_state.current_stage_index)

    # 等动画完成 → 由 UI 回调继续
```

### 6.3 节点链推进与组末识别

`ExplorationManager._advance_to(node_id)`:
```
原本逻辑：_advance_to(next_node_id) → run_state.advance_to(...)

改造：识别 $tarot_reveal / $stage_end / $run_end：
    if node_id == "$tarot_reveal":
        run_state.tarot_state.consume_current()
        run_state.current_node_id = ""
        run_state.tarot_state.current_card_id = ""  # 当前牌消化完
        # 不立即翻下一张，进入等待玩家点击状态
        state = State.IN_TAROT_REVEAL_WAIT
        TarotPile 高亮闪烁提示可点击
    elif node_id == "$stage_end":
        run_state.tarot_state.current_stage_index += 1
        if current_stage_index >= run_config.stages.size():
            Events.run_completed.emit()
        else:
            next_stage = run_config.stages[current_stage_index]
            tarot_state.start_stage(next_stage, run_seed)
            # 自动翻 stage_start 牌（魔术师）
            reveal_first_of_stage()
    elif node_id == "$run_end":
        Events.run_completed.emit()
    else:
        run_state.advance_to(node_id)
        _enter_current_node()
```

### 6.4 EffectStack 复用对齐

**重要发现**：当前 `EffectStack.push(effect, context)` 在战斗与塔罗间复用没有硬障碍——它只接收 `BaseEffect + Dictionary`，无类型耦合。

只需：
1. `TarotManipulationEffect` 继承 `BaseEffect`，读 `context.tarot_state`
2. 翻牌时调用栈机制：`RunManager` 本地持一个独立 `EffectStack`（**不是** 战斗用的 `SkillResolver.effect_stack`，避免跨场景生命周期问题）

```gdscript
# RunManager 内部
var _tarot_effect_stack: EffectStack = EffectStack.new()

func _execute_tarot_manipulations(card, tarot_state):
    var context = {
        "tarot_state": tarot_state,
        "run_config": run_config,
        "source_card_id": card.card_id,
        "character_stats": character_stats,
    }
    # ConfiguredEffect → 实例 + setup
    for ce in card.on_reveal_manipulations:
        var script = ce.effect_script_path
        var effect = load(script).new()
        effect.setup(ce.params)
        _tarot_effect_stack.push(effect, context)
    _tarot_effect_stack.resolve_all()
```

---

## 7. 5 种操控效果参数详表

`TarotManipulationEffect` 通过 `params.manipulation_type` 分支：

### 7.1 `insert_card` — 额外加入一张牌

```
params = {
    "manipulation_type": "insert_card",
    "card_id_to_insert": "hermit_shop",       # 插入牌的 id (run_config.stages 内查)
    "position": "top" | "bottom" | "random",
}
```
实现：从当前 stage 的候选牌池（TarotDeck.cards 中除已在 deck_pending 的）找到 card_id_to_insert 的 TarotCard，加入 `tarot_state.deck_pending`。

### 7.2 `delay_card` — 当前牌延后 N 张

```
params = {
    "manipulation_type": "delay_card",
    "delay_by": 3,                                # 重新插入 deck_pending[末尾-3] 位置
}
```
场景：当前牌已被翻但未消化，把它 pop 出 deck_consuming 顶并重新插到 deck_pending 倒数 N 位置。

**实施约束：仅可在 `on_reveal_manipulations` 触发的执行中调用**（因为此时 current_card_id 还在 deck_consuming 顶）。

### 7.3 `remove_by_tag` — 剔除后续标签所有牌

```
params = {
    "manipulation_type": "remove_by_tag",
    "tag": "battle",                              # 移除所有 tag 含 "battle" 的牌
    "scope": "remaining" | "all",
}
```
实现：遍历 `deck_pending`，移除所有 `card.tags.has(tag)` 的牌的 id（这些牌直接丢弃，进入 `tarot_state.discarded_in_stage: Array[String]`，不入 deck_revealed）。

### 7.4 `fetch_by_tag` — 找某标签卡置顶

```
params = {
    "manipulation_type": "fetch_by_tag",
    "tag": "shop",
    "count": 1,                                    # 置顶的牌数
}
```
实现：在 deck_pending 中找到 count 个 tags 含 tag 的牌，移到 deck_pending 顶（数组末尾）。

### 7.5 `choose_one_of_three`

```
params = {
    "manipulation_type": "choose_one_of_three",
    # 无额外参数 — 行为固定：取 deck_pending 顶 3 张，用 ChoiceService 选 1
}
```
实现：
1. `deck_pending.pop_back()` 3 次，得到 3 个 card_id
2. 用 `ChoiceService.show_options()` 弹出选择面板（已有 API）
3. 玩家选 1 张，重新放回 deck_pending 顶，其余进入 discarded_in_stage

**复用 ChoiceService**：项目已有 `Core/Choice/choice_service.gd`，可直接调用。

---

## 8. RunConfig 数据化迁移

### 8.1 旧硬编码结构对照

当前 `_build_test_run_config()` 构造 10 节点，本次按 3 关重构：

```
原 10 节点 → 3 关 × 3 张塔罗牌（demo 27 张塔罗/3 关）

【Stage 1 / 荒芜村庄入口】（4 张牌）
  1. 魔术师  → entry: prologue(叙事) → villager_event(选择1) → battle_1(教学) → $tarot_reveal
              [is_stage_start, tags=["narrative","tutorial"]]
  2. 战车    → entry: rune_event(选择2-研究/忽略) → battle_2(常规) → $tarot_reveal
              [tags=["choice","battle"]]
  3. 隐者    → entry: shop_access(独宾商人) → $tarot_reveal
              [tags=["shop"], on_reveal_manipulations=[insert_card(流浪商人牌)]]
  4. 力量    → entry: elite_battle(精英狂信者祭司) → $tarot_reveal
              [tags=["battle","elite"]]

【Stage 2 / 神秘祭坛】（5 张牌）
  1. 魔术师  → entry: stage2_intro(叙事) → $tarot_reveal
              [is_stage_start]
  2. 命运之轮 → entry: random_event(随机事件) → $tarot_reveal
              [tags=["event"], on_reveal_manipulations=[delay_card(2)]]
  3. 倒吊人  → entry: water_trial(检定) → $tarot_reveal
              [tags=["trial"]]
  4. 命运   → entry: preboss_shop(BOSS前商店) → $tarot_reveal
              [tags=["shop"]]
  5. 死亡    → entry: boss_mid(中阶BOSS) → $tarot_reveal
              [tags=["battle","boss"]]
              (stage_end 在末张而非"世界"的合理变体 — 详见 §10 设计取舍)

【Stage 3 / 古神低语】（3 张牌）
  1. 魔术师  → entry: stage3_intro → $tarot_reveal [is_stage_start]
  2. 高塔    → entry: notes(失败者笔记) → boss_strongest → $tarot_reveal
              [tags=["narrative","battle"]]
  3. 世界    → entry: boss_tentacle(BOSS战) → settlement(结算) → $run_end
              [is_stage_end, tags=["battle","boss","final"]]
```

（注：示例配置用 27 张牌分配，每关魔术师(1)开场 + 世界(21)末张 或死亡(13)末张的设计择一，详见 §10 风险点）

### 8.2 文件落盘

新增：

```
Data/
├── Runs/
│   └── demo_run.tres                          # RunConfig .tres
├── Decks/
│   ├── demo_stage1_deck.tres                  # TarotDeck .tres for stage 1
│   ├── demo_stage2_deck.tres
│   └── demo_stage3_deck.tres
├── Tarots/                                    # TarotCard .tres
│   ├── stage1_magician.tres                   # 每关的魔术师牌各自定义（因为绑不同节点）
│   ├── stage1_chariot.tres
│   ├── stage1_hermit.tres
│   ├── stage1_strength.tres
│   ├── stage2_magician.tres
│   ├── ...
│   └── stage3_world.tres
└── ( Battles/Cards/Enemies/Skills/Statuses 既有不变 )
```

**每关的魔术师牌独立 .tres 原因**：虽然 art_texture 相同（同一张 1_magician.png），但 entry_node_id 不同，必须独立 Resource。

### 8.3 `RunManager.gd` 改造

```
const DEMO_RUN_CONFIG := preload("res://Data/Runs/demo_run.tres")

# 替换 _build_test_run_config()
func _build_test_run_config() -> RunConfig:
    return DEMO_RUN_CONFIG             # 简单 1 行
```

迁移期间保留 `_build_test_run_config` 名字以兼容 `load_saved_run()` 现有调用，逐步重命名。

---

## 9. 存档 Schema 演进

### 9.1 字段对比

| 字段 | 旧版 | 新版 |
|---|---|---|
| `current_node_id` | 字符串 | 字符串（语义：当前节内节点或塔罗牌"指令"如 `$tarot_reveal`） |
| `visited_node_ids` | Array[String] | 不变 |
| `run_seed` | int | 不变 |
| `run_config_id` | "demo_run" | "demo_run" |
| **`tarot_state`** | 不存在 | 新增 |
| `tarot_state.current_stage_index` | — | int |
| `tarot_state.deck_pending` | — | Array[String] 牌 id |
| `tarot_state.deck_consuming` | — | Array[String] |
| `tarot_state.deck_revealed` | — | Array[String] |
| `tarot_state.discarded_in_stage` | — | Array[String]（被操控效果剔除的牌） |
| `tarot_state.current_card_id` | — | String |
| `tarot_state.current_node_id` | — | String |
| `tarot_state.stage_rng_seed` | — | int |

### 9.2 向后兼容

旧存档无 `tarot_state` 字段读出取默认空字典，`TarotState.load_from_save({})` 时回退：

- 用 `run_config.get_start_stage().cards` 重建 deck_pending（视为新关初始状态）
- `current_card_id` = ""
- 警告日志："读取旧版存档，塔罗状态重置"

旧存档若包含 `current_node_id` 仍指向原节点 id（如 "battle_1"），新版 `run_config.get_node_by_id("battle_1")` 必须能找到该节点（因为新 .tres 必须包含这些节点）。

---

## 10. 实施阶段拆分

| Phase | 目标 | 阶段产物 | 验证 |
|---|---|---|---|
| **P1** | 数据类定义 | 新增 `tarot_card.gd` / `tarot_deck.gd` / `tarot_state.gd` 三文件，单元测试 | 测试创建/洗牌/翻牌/消化 |
| **P2** | 周目配置数据化 | 将硬编码 10 节点改为 `Data/Runs/demo_run.tres` 等 .tres，旧 _build_test_run_config 删除 | Headless 启动跑通原流程 |
| **P3** | 流程引擎改造 | `RunState.advance_to` + `_handle_tarot_directive` + `ExplorationManager` 识别 `$tarot_reveal` 等 | 端到端三关流程跑通 |
| **P4** | 操控效果 | `tarot_manipulation_effect.gd` 5 种分支 + 测试 | 各分支单元测试 |
| **P5** | UI 层 | `TarotLayer` + `TarotPile` 按钮 + `TarotRevealedStrip` + 翻牌动画 | 视觉走通，玩家可点击翻牌 |
| **P6** | 存档改造 | `RunState.export_save/load_from_save` 扩展 + `SaveManager` 测试 | 存档中断、读档续翻牌验证 |
| **P7** | 集成测试 | tests/ 新增 `e2e_tarot_flow.tscn` | headless E2E 通过 |

每阶段测试遵循 `tests/` 现有模式（godot --headless）+ `lsp_diagnostics` 清洁。

---

## 11. 测试方案

### 11.1 单元测试

- `tests/test_tarot_state.tscn` —
  - TarotState.start_stage() 后 deck_pending 包含全部 cards
  - reveal_next() 弹出顶 + deck_pending 倒数
  - 5 种操控效果各分支单测（提供 mock TarotState）
- `tests/test_tarot_deck_shuffle.tscn` —
  - 首尾固定，其余洗入中间
  - order_constraints 满足
  - 满足约束的洗牌在合理次数内成功

### 11.2 集成测试

- `tests/e2e_tarot_flow.tscn` — 完整进周目 → 翻牌 → 战斗 → 关结束 → 下一关
- `tests/e2e_save_load_with_tarot.tscn` — 存档后读档，塔罗状态恢复正确

### 11.3 LSP/编译诊断

每次 `lsp_diagnostics` 在新增和修改文件上跑，无 error。

---

## 12. 风险点与待澄清

| 编号 | 风险 | 缓解 |
|---|---|---|
| R1 | 一关的魔术师牌（开始）与世界牌（末张）每张有不同的 entry_node_id，导致 .tres 文件冗余爆炸 | 设计原则：**所有关的魔术师都共用 0 魔术师.png 美术**，但 .tres 实例独立。MS 22 张美术 × N 关 = 22 张美术 + N×M 个 .tres。可接受 |
| R2 | 顺序约束 `order_constraints` 的拓扑算法实现复杂 | 退化策略：100 次 Fisher-Yates 随机洗牌，通过测试；不通过再实现拓扑 |
| R3 | 战斗节点失败路径 `defeat_next_node = ""` 与 `$run_end` / `$tarot_reveal` 语义重叠 | 明确化：BattleNode.defeat_next_node 空字符串 = 周目失败（用 Events.run_failed）；非空时填节点 id（可以是 `$tarot_reveal` 表示"失败也消化这张牌"） |
| R4 | EffectStack 复用时塔罗 effect 是否需要异步（如 choose_one_of_three 等玩家选择） | `choose_one_of_three` 调 `ChoiceService.show_options()` 本身 await 异步；EffectStack.resolve_all 需适配异步。**需查证**：当前 `effect_stack.resolve_all` 是同步 `while`，要改成 await 异步或 wrapped async。**实施前重点确认** |
| R5 | `RunState._handle_tarot_directive` 与 `current_node_id = ""` 的语义冲突（空可能表示"周目结束"也可能表示"等翻牌中"） | 引入显式状态机 `enum RunPhase { IN_NODE, AWAITING_TAROT, STAGE_TRANSITION, COMPLETE }`，不依赖空串判断 |
| R6 | 翻牌动画 0.5s 期间玩家能否进行其他交互 | 阻塞：动画期间禁用 TarotPile 按钮 + node 面板，动画结束才解锁 |
| R7 | 22 张美术对应 22 个大阿尔卡那原型，但用户配置"魔术师开场/世界收尾"是单关内行为，多关时如何复用？ | 每关独立 deck，关内"魔术师/世界"是同一张美术但每关独立的 .tres 实例 |

### 12.1 仍需用户拍板的设计选择

| 编号 | 选择 | 候选 |
|---|---|---|
| Q-A | 关末固定牌是"世界"21 还是可根据关的剧情选别的牌（如死亡13）? | A1: 始终"世界"<br>A2: 关卡设计者自定 is_stage_end 牌 |
| Q-B | 翻牌动画完成后是否自动进入节点，还是再需玩家点击进入？| B1: 动画结束 0.3s 后自动进<br>B2: 显示"进入"按钮等玩家点击 |
| Q-C | 5 种操控效果中 choose_one_of_three 操作时主流程阻塞等待玩家选择？ | C1: 阻塞（用 await ChoiceService）<br>C2: 异步（操控完成后回调继续） |
| Q-D | 隐士牌"额外加入商店卡"的商店节点从哪儿来？是 deck 设计者预设的"候选插入牌池"还是任选 ShopNode？ | D1: deck 的 hidden_card_pool 字段<br>D2: 在 TarotCard.on_reveal_manipulations 中硬引用 .tres |

(我倾向 A2 / B1 / C1 / D2，待用户确认后纳入最终版)

---

## 13. 文档变更预告

实施结束后更新：
- `Docs/PROJECT_STATUS.md` §10 第 1 项"周目配置硬编码"勾掉
- `Docs/PROJECT_STATUS.md` §2.2 探索流程描述补塔罗环节
- 若 `Docs/状态效果参数总表.md` 需补塔罗操控效果参数表

---

## 附录 A：现有 RunConfig.nodes 字段保留策略

为最小风险，旧字段 `nodes` 保留并在 `RunConfig.get_node_by_id(node_id)` 优先从 `stages` 中查（遍历 TarotDeck，遍历每张 TarotCard 的 entry_node 链），找不到再 fallback 到 `nodes` 数组。**实施时考虑迁完后**移除 nodes 字段。

## 附录 B：调用路径示例 — 玩家点击牌堆

```
1. 玩家点击 TarotPile 按钮
   → TarotPile.gd._on_pressed()
   → Events.tarot_pile_clicked.emit()

2. RunManager._on_tarot_pile_clicked() (信号回调)
   → if tarot_state.deck_pending.is_empty(): return
   → card = tarot_state.reveal_next()  # 弹顶
   → tarot_state.deck_consuming.push_back(card.card_id)
   → tarot_state.current_card_id = card.card_id
   → if card.on_reveal_effect: card.on_reveal_effect.apply(character_stats)
   → if not card.on_reveal_manipulations.is_empty():
       _execute_tarot_manipulations(card, tarot_state)  # 异步完成
   → Events.tarot_card_revealed.emit(card.card_id, tarot_state.current_stage_index)

3. TarotLayer._on_tarot_card_revealed(card_id, stage_index)
   → card = run_config.stages[stage_index].cards 找到 card_id 对应 TarotCard
   → TarotRevealAnim.play(card)  # 0.5s 翻牌动画
   → await animation_complete

4. 自动进入入口节点:
   → run_state.advance_to(card.entry_node_id)  # 真正的节点 id 如 "battle_1"
   → exploration_manager._enter_current_node()
```

(完整调用时序图见 §3.1 + §6.2 + 本附录 B)