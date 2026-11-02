# 塔罗探索设计文档 — Sisyphus 自评

> **评审对象**：`.sisyphus/plans/tarot-exploration-design.md` v1
> **评审角色**：senior architect only-read review
> **评审日期**：2026-08-12
> **背景**：momus 和 oracle 后台评审均因模型路由故障（subagent 全局走 glm-5 但仅 glm-5.2 在线）失败。改为我对自己的设计文档做严苛只读评审。我对项目代码已读透，挑的刺接地气。
> **方法**：基于扫描确认的事实（EffectStack 同步 while 循环、scry_effect 已有 await ChoiceService 先例、RunState 多处用空串判断等），按 7 节挑硬伤 + 文末结论。

---

## 1. 异步 EffectStack 复用陷阱

### 问题
**`choose_one_of_three` 操控效果必须 `await ChoiceService.request_choice()`，但 `EffectStack.resolve_all()` 是同步 `while not _stack.is_empty()` 循环（见 `Core/Resolver/effect_stack.gd:37-51`）**。

```gdscript
# 现有 resolve_all() 是同步的
func resolve_all() -> void:
    while not _stack.is_empty():
        var entry = _stack.pop_back()
        if entry.effect:
            entry.effect.execute(entry.context)   # 同步调用
```

`TarotManipulationEffect.execute()` 对 `choose_one_of_three` 分支要 `await`，**意味着 execute 必须 `async func`**。GDScript 协程特性：调用 async 函数返回 Signal/CoroutineState，不阻塞同步调用者。结果：`resolve_all` 的 while 循环会在 await 进入但未结束时立即弹出下一个 effect，**5 种操控在 choose_one_of_three 分支处会被并发出栈而非串行**。

### 证据
- 文档 §12 R4 自己提到了这点但未做决策
- `Core/Effects/scry_effect.gd:66` 已有 `await ChoiceService.request_choice(request)` 的事实——已经是个先例
- `effect_base.gd` 的 `func execute(_context)` 签名非 async，但 GDScript 允许子类声明 `await`，会让函数变成协程

### 风险
1. `choose_one_of_three` 翻出 3 张牌让玩家选，但 `resolve_all` 不等玩家选完就继续 pop 后续 effect
2. 后续 effect 在玩家决策时已经修改了 `deck_pending`，3 张选项里可能有 1 张已被消费/移除——状态错乱
3. 测试时不易暴露（异步竞争）

### 修订建议
**选定方案**：把 `EffectStack.resolve_all()` 升级为协程。**不是新设计**，scry_effect 早就在做类似的事（它的调用链是 SkillResolver 异步触发）。

```gdscript
# 修订后的 resolve_all()
func resolve_all() -> void:   # 注意：GDScript 函数内有 await 即自动成协程
    var iterations := 0
    while not _stack.is_empty():
        iterations += 1
        if iterations > MAX_RESOLVE_DEPTH:
            push_warning(...)
            _stack.clear()
            return
        var entry = _stack.pop_back()
        if entry.effect:
            await entry.effect.execute(entry.context)   # 关键：加 await
```

**兼容性验证要点**：
- 现有所有 `effect.execute()` 调用方都要能接受 await 协程返回值
- `SkillResolver._resolve_skill_effects()` 的 resolve_all 调用需要 await
- `battle_controller.gd` 中 effect_stack 相关调用需检查
- 单元测试 `e2e_combat_loop` 要补 `await` 验证回归

**修订设计文档**：
- §4.1.4 TarotManipulationEffect 的 execute 显式声明 `async func execute(context: Dictionary) -> void`（GDScript 用 await 即可，语法层面不要写 async 关键字）
- §3.2 新增决策 D6：`EffectStack.resolve_all()` 升级为协程（含 await），`SkillResolver` 调用方同步补 await；D4 操控效果链调用 `await _tarot_effect_stack.resolve_all()`
- §10 P4 描述补"EffectStack 异步化回归测试"子任务
- §12 R4 移除"需查证"措辞，标记为已决策

---

## 2. 状态机一致性 — `current_node_id` 空串语义冲突

### 问题
现有 `RunState` 大量依赖 `current_node_id == ""` 判断"周目结束"：
- `run_state.gd:102` `has_current_node()` → `not current_node_id.is_empty()`
- `run_state.gd:121` `is_complete()` → `current_node_id.is_empty()`
- `exploration_manager.gd:91-92` `if not has_current_node(): emit run_completed`

但 §4.2.2 的 `_handle_tarot_directive` 里 `$tarot_reveal` 会把 `current_node_id = ""`，这意味着 **"等待玩家翻牌"状态会被 `exploration_manager.gd:91` 误判为"周目结束"**——直接 emit `run_completed` → `end_run()` 删存档回主菜单。

### 证据
- §4.1.3 TarotState 字段
- §4.2.2 修订 advance_to 的 "$tarot_reveal" 分支：`tarot_state.current_node_id = ""`
- 但同文档 §4.2.2 的 `current_node_id`（顶层 RunState 字段）没有同步清空——文档自相矛盾
- §12 R5 提到要引入 `enum RunPhase` 但 §4.2.2 实现部分没落地

### 风险
组末节点（如教学战斗 battle_1 的组末）跳 `$tarot_reveal` 时，如果顶层 `current_node_id` 被同时设空：
1. `ExplorationManager._enter_current_node()` 重新执行（动画完成后调它）
2. 进 `_enter_current_node`，`has_current_node()` 返回 false
3. `run_completed.emit` → `RunManager.end_run()` 删存档回主菜单
4. 玩家永远翻不了第二张牌——**流程直接死掉**

### 修订建议
**重构顶层 advance_to 逻辑，引入显式 phase 状态**。原 §4.2.2 的实现要明确改成：

```gdscript
# Core/Run/run_state.gd 新增
enum Phase { IN_NODE, AWAITING_TAROT_REVEAL, STAGE_TRANSITION, COMPLETE }
var phase: Phase = Phase.AWAITING_TAROT_REVEAL   # 新周目初始等翻第一张

func advance_to(node_id: String) -> void:
    if node_id.begins_with("$"):
        _handle_tarot_directive(node_id)
        return
    if not current_node_id.is_empty():
        visited_node_ids.append(current_node_id)
    current_node_id = node_id
    tarot_state.current_node_id = node_id
    phase = Phase.IN_NODE

func _handle_tarot_directive(d: String) -> void:
    match d:
        "$tarot_reveal":
            tarot_state.consume_current()
            tarot_state.current_card_id = ""
            phase = Phase.AWAITING_TAROT_REVEAL
        "$stage_end":
            phase = Phase.STAGE_TRANSITION
            tarot_state.start_stage(run_config.stages[tarot_state.current_stage_index + 1], run_seed)
            phase = Phase.AWAITING_TAROT_REVEAL
        "$run_end":
            phase = Phase.COMPLETE
            current_node_id = ""
        _: push_warning("Unknown tarot directive: " + d)

# 同步修改：
func has_current_node() -> bool:
    return phase != Phase.COMPLETE    # 不再用空串
func is_complete() -> bool:
    return phase == Phase.COMPLETE
```

**同步修改 `ExplorationManager._ready` 和 `_enter_current_node` 的入口判断**：基于 phase 决定分发路径而不是空串。

**修订设计文档**：
- §4.1.3 TarotState 不再持有 `current_node_id`，整个 RunState 只保留一个顶层 `current_node_id`（语义为"塔罗牌组内当前节点 id，phase=IN_NODE 时有效"）
- §4.2.2 RunState 重写要给出完整字段+方法（包括 enum Phase）
- §3.2 决策 D7：引入 RunPhase enum，废弃空串语义
- §12 R5 移除"待引入"措辞，标记为强制必做项

---

## 3. 5 种操控效果的实现细节缺口

### 问题 3.1 — `delay_card` 多次调用顺序
**问题**：§7.2 注"仅可在 on_reveal_manipulations 触发的执行中调用"，但没说**同一张牌的 on_reveal_manipulations 里配 2 条 delay_card 会怎样**（例如隐士牌同 on_reveal 配 insert + delay 各一条）。

**分析**：
- 第 1 条 delay_card(N=3) pop 当前牌出 deck_consuming，插到 deck_pending 倒数第 3
- 第 2 条 delay_card 此时会找不到 current_card_id（已被第 1 条弹出未消化）——栈杆指向空

**修订建议**：明确 `delay_card` 只能 1 张牌的 on_reveal 里出现 0 或 1 次，多次或跨牌链式触发判非法并在 ConfiguredEffect 验证阶段报错。文档 §7.2 加约束行。

### 问题 3.2 — `insert_card` 的 card_id_to_insert 来源
**问题**：§7.1 参数 `card_id_to_insert: "hermit_shop"`，但**此 id 对应的 TarotCard 实例从哪里来**未说清。

**分析**：
- 当前 stage 的 TarotDeck.cards 不包括 insert_card 引入的"额外牌"——因为它不是常规候选
- §8.1 示例"流浪商人"是个独立 ShopNode，按 §4.1.1 它属于 TarotCard 实例，那就必须在某个 TarotDeck.cards 里
- 但用户设计意图："隐士牌加入商店"——意味着这个 ShopNode 是临时被插入流程，不在 stage 正常牌序

**修订建议**：明确**延后/隐藏牌池**——TarotDeck 加 `hidden_cards: Array[TarotCard]` 字段，这些牌不在初始 deck_pending 中，但可被 insert_card 通过 id 找到。操控效果实现：
```gdscript
func _do_insert_card(tarot_state, params):
    var deck = run_config.stages[tarot_state.current_stage_index]
    var card = deck.hidden_cards.find by id params.card_id_to_insert
    if card:
        match params.position:
            "top":    tarot_state.deck_pending.push_back(card.card_id)
            "bottom": tarot_state.deck_pending.push_front(card.card_id)
            "random": tarot_state.deck_pending.insert(rng.randi_range(0, size), card.card_id)
```
§4.1.2 TarotDeck 加 `hidden_cards` 字段。§7.1 描述补此来源。

### 问题 3.3 — `remove_by_tag` 的 `deck_discarded_in_stage` 字段缺失
**问题**：§9.1 存档 schema 里有 `tarot_state.discarded_in_stage: Array[String]`，但 §4.1.3 TarotState 类字段定义里**没有声明此字段**，§7.3 也没说"剔除的牌存哪个字段"。

**修订建议**：§4.1.3 TarotState 字段补 `var discarded_in_stage: Array[String] = []`，§7.3 实现描述补"剔除的牌 id 进入 tarot_state.discarded_in_stage 不再参与本关流程"。

### 问题 3.4 — `fetch_by_tag` 的 count 边界
**问题**：§7.4 `count: 1`，如果 deck_pending 中符合条件的牌不足 count 怎么办？未说。

**修订建议**：§7.4 补"若不足 count，则取实际符合数量；若无符合，effect  no-op 并日志警告"。

### 问题 3.5 — `choose_one_of_three` 与当前牌的关系
**问题**：§7.5 "取 deck_pending 顶 3 张"——这是 **deck_pending 顶**还是 **deck_consuming 顶**？如果 choose_one_of_three 是在 on_reveal_manipulations 执行（此时当前牌已 pop 进 deck_consuming），那么"取 deck_pending 顶 3 张"语义正确（取未翻的 3 张）。但如果 choose_one_of_three 用于非 on_reveal 上下文就行为不明。

**修订建议**：§7.5 补"choose_one_of_three 仅可作为 on_reveal_manipulations 出现，作用域是下一批未翻牌"。

---

## 4. 存档向后兼容

### 问题
§9.2 说旧存档 `current_node_id="battle_1"` 读出时回退：
> 用 run_config.get_start_stage().cards 重建 deck_pending（视为新关初始状态）

但**这是错的**。

**分析**：
- 旧存档 current_node_id="battle_1" 表示玩家进度在 battle_1 节点
- 新版 demo_run.tres 必须包含 battle_1 节点（§8.1 重构里也确实保留了）
- 但**新版 RunState.advance_to("battle_1")** 的语义变了——它会进入 IN_NODE phase 且把 current_node_id 设为 "battle_1"
- 然而**新版没有"$tarot_reveal"前置 relation**——battle_1 不是任何塔罗牌的 entry_node_id！ExplorationManager 进 battle_1 节点没问题，但**完成 battle_1 后跳 `$tarot_reveal` 时塔罗状态怎么补**？读档时 TarotState 是不是"略过魔术师/孤儿/战车……直接把 battle_1 当 stage1 牌 2 的 entry 在执行"？

这本质是个不可调和的状态迁移问题：旧版"节点是扁平图"，新版"节点是塔罗牌下挂的子节点"，**旧存档的 progress 信息在新版里没有对应的塔罗 phase**。

### 证据
- §8.1 把原 10 节点重组为 27 张塔罗牌，节点重新分组，原节点 battle_1 在新结构中归属"stage1 魔术师牌"还是"stage1 战车牌组末"？文档没说清
- §9.2 只描述了 tarot_state 空时的回退，没描述 current_node_id 的语义迁移

### 风险
- 老玩家用旧存档读新版会停在某个错误的塔罗 phase，进退两难
- 即便只用于开发期内部测试旧存档，也容易踩雷

### 修订建议
**简单粗暴方案：废弃旧存档支持，新版本首次启动删除存档**。
```gdscript
# SaveManager._ready 或 RunManager._ready 检查存档版本
const SAVE_VERSION := 2   # 旧版是 1
if SaveManager.has_save():
    var data = SaveManager.load_game()
    if int(data.get("save_version", 1)) < SAVE_VERSION:
        Log.s("存档版本不兼容，删除旧存档")
        SaveManager.delete_save()
```
**理由**：Demo 1.0 已发版但项目无实际玩家基础、Demo1.13+ 都还在迭代，兼容旧存档是投入产出比极低的事。在存档 schema 里加 `save_version` 字段，每次 schema 升级就 bump，旧版本识别即删。

**修订设计文档**：
- §9 存档 schema 顶部新增 `save_version: int = 2`
- §9.2 改为"旧存档检测到 save_version<2 直接删除"
- §12 新增风险 R8：存档 schema 升级有版本号管理机制不兼容即删

---

## 5. RunConfig.nodes 双源查询

### 问题
§4.2.1 同时保留：
```
@export var stages: Array[TarotDeck] = []
@export var nodes: Array[ExploreNodeBase] = []   # 兼容性保留
```
§附录 A 说 `get_node_by_id()` "优先从 stages 找, fallback 到 nodes"。

**问题**：双源并存意味着某 BattleNode 可能在 stages（通过 TarotCard.entry_node_id）和 nodes 数组里**同时存在**（迁移期间尤其可能）。

### 证据
- §4.2.1 `get_node_by_id` 没给完整实现，§附录 A 描述模糊
- §10 P2 说"将硬编码 10 节点改为 .tres"但没说 nodes 字段在 P2 结束后是否彻底清空

### 风险
- 同一 BattleNode 在双源→`get_node_by_id` 优先取 stages 的副本，nodes 里那份被忽略
- 但 `_grant_battle_rewards` 通过 `_pending_battle_node` 拿 reference——若 BattleNode 引用来自 stages 但 config 在战斗结束后 release 时只走 stages 路径，nodes 那份仍然存在（**ref count 不归零**）
- 重复节点导致奖励发两次的边界情况

### 修订建议
**原则**：`nodes` 字段保留但不参与运行时查询，仅用于**数据迁移工具的来源**。

```gdscript
# RunConfig.get_node_by_id 只查 stages，绝不 fallback
func get_node_by_id(node_id: String) -> ExploreNodeBase:
    if node_id.is_empty(): return null
    for deck in stages:
        for card in deck.cards:
            var node := _find_in_card_chain(card, node_id)
            if node: return node
            for hidden in deck.hidden_cards:
                var n2 := _find_in_card_chain(hidden, node_id)
                if n2: return n2
    push_error("[RunConfig] 未找到节点: %s" % node_id)
    return null

# 节点链查找辅助：从 card.entry_node_id 起沿 next_node_id 走到组末或nil
func _find_in_card_chain(card: TarotCard, target: String) -> ExploreNodeBase:
    var cur_id = card.entry_node_id
    while not cur_id.is_empty() and not cur_id.begins_with("$"):
        var node = _nodes_index.get(cur_id)   # 预建的 id→node 索引
        if node.id == target: return node
        cur_id = node.next_node_id
    return null
```

**额外**：RunConfig 加 `_nodes_index: Dictionary` 缓存，首次查询时建索引，避免每次线性遍历。

**修订设计文档**：
- §4.2.1 `nodes` 字段标记为 `[DEPRECATED]`，仅在迁移工具使用
- §4.2.1 `get_node_by_id` 给出上面完整实现，**fallback 路径删除**
- §10 P2 任务末尾加："P2 完成后旧 nodes 字段清空、保留为废弃字段供迁移工具识别其它周目"
- §附录 A 改述为"`nodes` 字段保留为数据迁移工具使用，运行时不查询"

---

## 6. UI 实施可行性

### 问题 6.1 — "牌堆正上移动一格"动效与 VBoxContainer 自动布局冲突
**问题**：§5.3 说"新翻的牌插入 VBoxContainer 最末位置（紧贴 TarotPile 上方）"。

但 VBoxContainer 的子节点顺序约定俗成是从顶到底渲染。如果"最末位置"=最底=最贴近 TarotPile，那"新翻的牌插最末"会导致：旧行=child index 较小=排在 VBox 上方，新翻=child index 最大=排在 VBox 底部→**正好相反**——想要"最新牌插最底"反而要 `move_child(item, 0)`（插到最前）。

**证据**：§5.3 描述"新翻的牌插在最底（strip 最末位置）" + "旧行为旧牌被推到上方数组的开头" — 这正好是 VBoxContainer 反向（要用 `move_child(new_item, 0)`）。

**修订建议**：§5.3 描述修正——
- 新翻的牌用 `add_child(item)` + `move_child(item, 0)` 插到 VBoxContainer 顶部
- 旧牌被自然下推（VBoxContainer 自动布局把 child index 大的排在下方）
- "牌堆正上方的最新牌"=VBox 顶部
- "往上的旧牌"=VBox 较高 child index
- ScrollContainer 滚动条默认滚到顶（保持新牌可见），滚轮往下看更老的牌

### 问题 6.2 — ScrollContainer + 增删子节点时滚动位置
**问题**：ScrollContainer 在子节点 add/remove 时会保持原 scroll 位置，导致新翻的牌不在屏内。需要主动 `scroll_vertical = 0`。

**修订建议**：§5.3 补一步 `tarot_strip.scroll_container.scroll_vertical = 0` 在新 item 入场动画前。

### 问题 6.3 — 翻牌动画阻塞主流程的 await 写法
**问题**：§5.2 步骤 4 "TarotRevealAnim 全屏播放翻牌动画 0.5s" 后再"动画结束后进入节点"。GDScript 协程要在 RunManager 的 `reveal_next_tarot()` 里直接 `await TarotRevealAnim.play(card)`，但 RunManager 是 autoload Node，autoload 里 await 是合法的（不是 _ready/_process 阶段），但 UI 节点 TarotRevealAnim 必须在 autoload 路径上能访问到——autoload 不应直接持有 scene 内的 Control 节点。

**证据**：§5.1 TarotRevealAnim 在 exploration.tscn 内，而 RunManager 是 autoload 单例。

**修订建议**：架构调整为**事件驱动**而不是 RunManager await UI：
1. `RunManager.reveal_next_tarot()` 完成 effect 应用 + emit `Events.tarot_card_revealed`
2. **不 await 动画**
3. `TarotRevealAnim` 监听 `tarot_card_revealed` 信号，自己播 0.5s 动画
4. 动画结束 `TarotRevealAnim._on_anim_finished()` 发 `Events.tarot_ready_to_enter.emit(card)`
5. `ExplorationManager._on_tarot_ready_to_enter(card)` → 进入 entry 节点

这样动画阻塞由 UI 自管，**主流程解耦**。§3.2 决策 D4 的"0.5s 阻塞"语义实际靠信号顺序保证，不需要 RunManager 协程。

**修订设计文档**：
- §4.2.5 Events 新增信号 `tarot_ready_to_enter_node(card_id)`
- §4.2.3 RunManager.reveal_next_tarot 不 await 动画，只 emit
- §5.2 时序图修订 4-6 步骤
- §3.2 D4 描述改为"翻牌动画 0.5s 内 ExplorationManager 不进入入口节点，由 Events.tarot_ready_to_enter_node 信号触发进入"
- §12 R6 关于动画期间禁用交互的实现方式：靠 Events 信号驱动而非手动锁

---

## 7. Phase 间依赖与并行机会

### 问题
§10 列 7 个 phase P1→P7 严格串行。**部分依赖其实不严格**：

### 7.1 P3 流程引擎不依赖 P4 操控效果
**问题**：§10 P3 "流程引擎改造"实际只需要 P1 的 TarotState（识别 `$tarot_reveal` 等指令），不需要 P4 的 5 种操控效果——除非把"隐士牌插入商店"作为 P3 端到端测试的必经路径。

**修订建议**：P3 测试用最小塔罗 deck（魔术师 + 中间一张叙事牌 + 世界），不配 on_reveal_manipulations，**P3 完成后即可进 P5 UI**。P4 操控效果可与 P5 UI 并行。

### 7.2 P5 UI 依赖 P3 后半，可提前启动
**问题**：§10 P5 列在 P4 之后。

**修订建议**：
- 调整顺序为 **P1 → P2 → P3 → (P4 异步并行 P5) → P6 → P7**
- P5 UI 用 mock TarotState 实现翻牌动画与 strip UI，**不依赖操控效果**
- 操控效果 P4 也独立，可用单测覆盖

### 7.3 P6 存档改造实际依赖 P1 + P3 完成（不需要 UI）
**问题**：§10 P6 列在 P5 后。

**修订建议**：P6 实际可以挪到 P3 后完成一半（TarotState 已存在即可写存档），UI 加入不影响存档 schema。**P6 schema 设计**可与 P1 同步（spec 先冻结）。

**重构 Phase 划分**：
```
P1 数据类 + TarotState     ─┐
P6 存档 schema 设计 (spec)  │←─ 同步冻结
                            ┘
P2 RunConfig 数据化         ── 依赖 P1
P3 流程引擎                 ── 依赖 P1, P2
P4 操控效果 (并行 P5)       ── 依赖 P1, 异步 EffectStack 升级
P5 UI                       ── 依赖 P3
P6 存档实现                 ── 依赖 P1, P3 (schema 已定)
P7 集成测试                 ── 依赖全部
```

### 7.4 EffectStack 异步升级是横切性变更
**问题**：§10 没把 EffectStack 异步化单独列为 phase，但它是 P4 的前置依赖，且会修改战斗侧 SkillResolver 的调用——影响现有所有战斗测试。

**修订建议**：把"EffectStack.resolve_all 异步化 + 战斗回归测试"作为 **P3.5 单列**（独立任务）或并入 P1，不能放在 P4。修订后 phase 顺序为：
```
P1 数据类 + TarotState
P1.5 EffectStack 异步化 + 战斗测试回归
P2 RunConfig 数据化
P3 流程引擎
P4 操控效果 (并行 P5)
P5 UI
P6 存档
P7 集成测试
```

---

## 8. 总体判断

**可否进入 P1 实施？** → **修订后是**。

**必须修订项**（影响落地的硬伤，不修不能动）：
1. §1 异步 EffectStack 显式升 `resolve_all` 为协程（§3.2 加 D6）
2. §2 RunPhase enum 引入，废弃 current_node_id 空串语义（§4.2.2 完整重写，§3.2 加 D7）
3. §4 存档 schema 加 save_version，旧版检测即删（§9 顶部加，§9.2 改）
4. §5 RunConfig.nodes 不参与运行时查询（§4.2.1 get_node_by_id 完整实现，§附录 A 改）
5. §6.3 翻牌动画用 Events 信号驱动而非 RunManager await UI（§4.2.5 加信号，§4.2.3 改，§5.2 时序改）
6. §7 EffectStack 异步化列为 P1.5 单独阶段（§10 phase 重排）

**建议修订项**（不影响落地但更稳健）：
- §3.1 delay_card 限制 each card 仅 1 次配置
- §3.2 insert_card 来源改为 TarotDeck.hidden_cards（§4.1.2 加字段）
- §3.3 TarotState 加 discarded_in_stage 字段
- §3.5 choose_one_of_three 限定 on_reveal 上下文
- §6.1 VBoxContainer 子节点顺序修正
- §6.2 ScrollContainer 主动 scroll_to_top
- §7 Phase 拆分调整

**保留项**（不动）：
- §3.2 5 个核心决策 D1-D5（用户已拍板，不推翻）
- §4.1-§4.4 类设计大方向
- §8 数据化迁移整体思路

---

## 9. 后续动作

1. 把本评审的 6 项必须修订 + 部分建议修订合入 `tarot-exploration-design.md` v2
2. 与用户对齐 §12.1 的 4 个待拍板小选项 (Q-A/B/C/D)
3. 等用户拍板 + v2 文档完成后，进入 P1.5 / P1 实施