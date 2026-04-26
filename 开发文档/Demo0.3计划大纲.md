# Demo 0.3 计划大纲：卡牌 · 牌型 · 技能 · 效果 · 交互

> 目标：在 MVP 基础上完善核心战斗系统，使其可体验完整的"选牌→识别牌型→触发技能→效果结算→目标选择"闭环。
> 前置：Demo 0.2.x 已有最小回合循环、基本牌型（单张/对子/三条）、简化 AI、基本 UI。

---

## 一、卡牌系统（CardData 模板扩展）

### 1.1 CardData Resource 字段设计

```
CardData (extends Resource)
├── 基础属性
│   ├── id: String              # 唯一标识（如 "spade_5", "heart_K"）
│   ├── suit: Suit              # 花色枚举: SPADE / HEART / CLUB / DIAMOND
│   ├── rank: int (1-13)        # 点数: 1=A, 2-10, 11=J, 12=Q, 13=K
│   ├── card_type: CardType     # 类型枚举: NORMAL / PASSIVE_HOLD / PASSIVE_TRIGGER / ACTIVE / JOKER
│   └── cost: int               # 预留：打出消耗（当前默认 0）
├── 显示属性
│   ├── display_name: String    # 卡牌名称（如 "黑桃5", "源源不断"）
│   ├── description: String     # 效果描述文本
│   ├── art: Texture            # 牌面素材/插画
│   ├── suit_icon: Texture      # 花色图标（可自动推导）
│   └── frame_style: int       # 边框风格（普通/JQK/王牌）
└── 功能属性（V1+）
    ├── tags: Array[String]     # 标签（如 "fire", "heal", "curse"）
    └── special_effect_id: String  # JQK 特殊效果 ID（关联 SkillData）
```

### 1.2 卡牌类型枚举

```gdscript
enum CardType {
    NORMAL,           # 普通数字牌 (A-10)，通过花色决定单张技能
    PASSIVE_HOLD,     # 持有型 (JQK)：在牌库中时持续生效
    PASSIVE_TRIGGER,  # 被动触发型 (JQK)：作为非单张牌型一部分时触发额外效果
    ACTIVE,           # 主动型 (JQK)：单张打出时可触发替代技能
    JOKER,            # 双王 (大王/小王)：角色专属奥义
}
```

### 1.3 Demo 0.3 范围

| 范围 | 内容 | 数量 |
|------|------|------|
| **必做** | 普通数字牌 (4花色 × A-10) | 40 张 |
| **必做** | 每花色 1 张演示用 JQK | 4 张（各类型各 1 张） |
| **延后** | 完整 JQK 体系 (12 张) | V1 |
| **延后** | 双王 | V2 |

### 1.4 具体卡牌示例（Demo 0.3 JQK 演示）

| 卡牌名 | 花色 | 点数 | 类型 | 效果 |
|--------|------|------|------|------|
| 暗黑之枪 | ♠ | K | 持有型 | 在牌库时始终拥有"死神标记"技能 |
| 源源不断 | ♥ | J | 持有型 | 在牌库时，治疗效果 +1 |
| 鎏金 | ♣ | K | 被动触发型 | 作为牌型一部分打出时，该技能伤害转为真实伤害 |
| 验牌 | ♦ | Q | 主动型 | 单张打出时可触发"窝腰阉派"（查看牌堆顶3张并排列） |

---

## 二、牌型系统（PatternTypes + PatternEngine 扩展）

### 2.1 牌型枚举扩展

```gdscript
enum Type {
    INVALID,
    SINGLE,            # 单张（1张）
    PAIR,              # 对子（2张同点数）
    THREE_OF_A_KIND,   # 三条（3张同点数）
    STRAIGHT,          # 顺子（5张连续点数，可跨花色）
    FLUSH,             # 同花（5张同花色，点数不连续）
    FULL_HOUSE,        # 葫芦（3+2，三条点数+对子点数）
    FOUR_OF_A_KIND,    # 四条（4张同点数）
    # V1+:
    # STRAIGHT_FLUSH,  # 同花顺
    # FIVE_OF_A_KIND,  # 五条（角色奥义触发牌型）
}
```

### 2.2 牌型识别优先级（高→低）

识别时选择最高优先级的合法牌型：

| 优先级 | 牌型 | 张数 | 条件 |
|--------|------|------|------|
| 7 | 四条 | 4 | 4张同点数 |
| 6 | 葫芦 | 5 | 3张同点数 + 2张同点数 |
| 5 | 同花 | 5 | 5张同花色 |
| 4 | 顺子 | 5 | 5张点数连续（A可作1或接在K后） |
| 3 | 三条 | 3 | 3张同点数 |
| 2 | 对子 | 2 | 2张同点数 |
| 1 | 单张 | 1 | 任意1张 |
| 0 | 无效 | 其他 | 不匹配任何牌型 |

### 2.3 PatternEngine 扩展实现要点

```
pattern_engine.gd (改造)
  detect(cards: Array) -> PatternTypes.Type
    ├── cards.size() == 1 → SINGLE
    ├── cards.size() == 2 → 检查 PAIR
    ├── cards.size() == 3 → 检查 THREE_OF_A_KIND
    ├── cards.size() == 4 → 检查 FOUR_OF_A_KIND
    ├── cards.size() == 5 → 按优先级检查:
    │     FULL_HOUSE → FLUSH → STRAIGHT
    └── 其他 → INVALID

辅助函数:
  _is_same_rank(cards) → bool        # 已有
  _is_flush(cards) → bool            # 新增：全部同花色
  _is_straight(cards) → bool         # 新增：点数连续（含A=1或A=14）
  _is_full_house(cards) → bool       # 新增：3+2组合
  _count_by_rank(cards) → Dictionary # 新增：按点数分组计数
```

---

## 三、技能系统（SkillData 模板完善 + 具体技能设定）

### 3.1 SkillData Resource 模板

```
SkillData (extends Resource)
├── 基础属性
│   ├── id: String                     # 唯一标识（如 "skill_spade_single"）
│   ├── skill_name: String             # 技能名称（如 "暗影刺击"）
│   ├── description: String            # 描述文本
│   ├── icon: Texture                  # 技能图标
│   └── sound: AudioStream             # 技能音效
├── 触发条件
│   ├── trigger_pattern: PatternTypes.Type  # 触发牌型
│   ├── trigger_suit: CardData.Suit    # 花色限制（-1 表示不限花色）
│   └── trigger_rank_min: int          # 点数范围限制（预留）
├── 目标
│   ├── target_type: TargetType        # SELF / SINGLE_ENEMY / ALL_ENEMIES / ALL
│   └── needs_targeting: bool          # 是否需要玩家手动选目标
└── 效果
    ├── effects: Array[EffectData]     # 效果列表（按顺序执行）
    └── base_value: int                # 基础数值（可被效果引用）
```

### 3.2 目标类型枚举

```gdscript
enum TargetType {
    SELF,           # 自身
    SINGLE_ENEMY,   # 单个敌人（需手动选择）
    ALL_ENEMIES,    # 全体敌人
    ALL,            # 全场（自身+全体敌人）
}
```

### 3.3 Demo 0.3 具体技能列表

#### 单张技能（按花色区分）

| 技能名 | 触发牌型 | 花色 | 目标 | 效果 |
|--------|---------|------|------|------|
| 暗影刺击 | 单张 | ♠ | 单个敌人 | 造成 1 点伤害 |
| 生命脉动 | 单张 | ♥ | 自身 | 治疗 1（弃牌堆底1张→就绪牌堆底） |
| 蚀甲之触 | 单张 | ♣ | 单个敌人 | 削弱敌方 1 点护甲 |
| 星盾凝聚 | 单张 | ♦ | 自身 | 获得 1 点护甲 |

#### 牌型技能（Demo 0.3 每种牌型至少 1 个默认技能）

| 技能名 | 触发牌型 | 花色限制 | 目标 | 效果 |
|--------|---------|---------|------|------|
| 双重打击 | 对子 | 无 | 单个敌人 | 造成 4 点伤害 |
| 三连轰击 | 三条 | 无 | 单个敌人 | 造成 8 点伤害 |
| 风暴之刃 | 顺子 | 无 | 全体敌人 | 对全体造成 5 点伤害 |
| 元素洗礼 | 同花 | 无 | 自身+敌人 | 按花色触发不同效果（见下方） |
| 铁壁奇兵 | 葫芦 | 无 | 自身 | 获得 6 点护甲 + 对单敌造成 6 点伤害 |
| 毁灭重拳 | 四条 | 无 | 单个敌人 | 造成 15 点伤害 |

#### 同花特殊效果（按花色分支）

| 花色 | 效果 |
|------|------|
| ♠ 同花 | 对全体敌人造成 6 点伤害 |
| ♥ 同花 | 治疗 5（弃牌堆底5张→就绪牌堆底） |
| ♣ 同花 | 削弱全体敌人 3 点护甲 + 对全体造成 2 点伤害 |
| ♦ 同花 | 获得 8 点护甲 |

---

## 四、效果系统（Effect 模板 + 具体效果类）

### 4.1 Effect 基类模板

```
Effect (extends RefCounted)
├── amount: int              # 效果数值
├── sound: AudioStream       # 音效（可选）
└── execute(targets, context) → void   # 虚方法，子类覆写
```

其中 `context: Dictionary` 传递上下文信息：
```gdscript
{
    "caster": Node,              # 施法者（玩家/敌人）
    "cards": Array[CardData],    # 触发本次技能的卡牌组
    "pattern_type": int,         # 牌型
    "skill_data": SkillData,     # 技能数据
}
```

### 4.2 Demo 0.3 具体效果类

| 效果类 | class_name | 描述 | 参数 |
|--------|-----------|------|------|
| 造成伤害 | DamageEffect | 对目标造成 amount 点伤害 | amount: int |
| 获得护甲 | BlockEffect | 为目标增加 amount 点护甲 | amount: int |
| 削弱护甲 | StripBlockEffect | 削弱目标 amount 点护甲 | amount: int |
| 治疗 | HealEffect | 弃牌堆底 amount 张→就绪牌堆底 | amount: int |
| 额外抽牌 | DrawEffect | 额外抽 amount 张牌 | amount: int |
| 增强摸牌数 | BuffDrawEffect | 本场/本回合摸牌数 +amount | amount: int, duration: int |

### 4.3 效果执行流水线

```
SkillResolver.resolve(cards, pattern_type)
  │
  ├── 1. 查找匹配的 SkillData（按 pattern + suit 匹配）
  ├── 2. 确定目标（TargetType → 自动或等待玩家选择）
  ├── 3. 构造 context 上下文
  ├── 4. 按顺序执行 SkillData.effects 中的每个 EffectData
  │     for effect_data in skill.effects:
  │         var effect := EffectFactory.create(effect_data)
  │         effect.execute(targets, context)
  └── 5. 广播 Events.skill_resolved
```

---

## 五、交互系统（技能 Token + 拖拽指定目标）

### 5.1 核心交互流程

```
┌─────────────────────────────────────────────────────────────┐
│  1. 玩家在手牌中点选卡牌                                      │
│     → HandUI 实时更新选中状态                                  │
├─────────────────────────────────────────────────────────────┤
│  2. PatternEngine 实时检测选中卡牌的牌型                        │
│     → Events.pattern_updated(type, text)                    │
├─────────────────────────────────────────────────────────────┤
│  3. 如果牌型合法（非 INVALID），查询对应的 SkillData              │
│     → 在 UI 中显示「技能 Token」按钮                           │
│     → Token 上显示：技能图标 + 技能名 + 效果预览                 │
├─────────────────────────────────────────────────────────────┤
│  4a. 技能目标 = SELF / ALL_ENEMIES / ALL（无需选目标）           │
│     → 玩家点击 Token → 直接释放技能                            │
│                                                             │
│  4b. 技能目标 = SINGLE_ENEMY（需选目标）                        │
│     → 玩家拖拽 Token → 出现瞄准线（抛物线）                     │
│     → 拖到敌人上松开 → 释放技能                                │
│     → 拖到空白区域松开 → 取消                                  │
├─────────────────────────────────────────────────────────────┤
│  5. 技能执行 + 效果结算 + 卡牌进入弃牌堆                        │
│     → Events.skill_resolved                                 │
│     → UI 刷新                                               │
└─────────────────────────────────────────────────────────────┘
```

### 5.2 技能 Token UI 设计

```
SkillTokenUI (extends Control)
├── 节点结构
│   ├── Panel (背景板)
│   ├── Icon (TextureRect - 技能图标)
│   ├── NameLabel (Label - 技能名)
│   ├── DescLabel (Label - 效果预览文本)
│   └── DropPointDetector (Area2D - 拖拽目标检测)
├── 状态
│   ├── HIDDEN: 未选中合法牌型时隐藏
│   ├── VISIBLE: 显示技能信息，等待玩家操作
│   ├── DRAGGING: 玩家拖拽中，显示瞄准线
│   └── TARGETING: 悬浮在有效目标上，高亮确认
├── 信号
│   ├── skill_activated(skill_data, targets)  # 技能确认释放
│   └── skill_cancelled                       # 取消释放
└── 显示位置
    → 手牌区上方居中 / 牌型提示区旁边
```

### 5.3 瞄准线（复用教程的 CardTargetSelector 模式）

```
SkillTargetSelector (extends Node2D)
├── 功能：绘制从 Token 到鼠标位置的抛物线
├── 节点
│   ├── Area2D (目标检测碰撞)
│   └── CanvasLayer → Line2D (抛物线)
├── 事件监听
│   ├── Events.skill_aim_started → 进入瞄准模式
│   └── Events.skill_aim_ended → 退出瞄准模式
└── 教程参考：card_target_selector.gd 的抛物线算法
```

---

## 六、需要新增/修改的文件清单

### 新增文件

| 文件路径 | class_name | 职责 |
|---------|-----------|------|
| `Core/Pattern/pattern_types.gd` | PatternTypes | 扩展枚举（已有，改造） |
| `Core/Pattern/pattern_engine.gd` | PatternEngine | 扩展识别算法（已有，改造） |
| `Core/Effects/effect_base.gd` | EffectBase | 效果基类 (RefCounted) |
| `Core/Effects/damage_effect.gd` | DamageEffect | 伤害效果 |
| `Core/Effects/block_effect.gd` | BlockEffect | 护甲效果 |
| `Core/Effects/strip_block_effect.gd` | StripBlockEffect | 削甲效果 |
| `Core/Effects/heal_effect.gd` | HealEffect | 治疗效果 |
| `Core/Effects/draw_effect.gd` | DrawEffect | 抽牌效果 |
| `Core/Resolver/skill_resolver.gd` | SkillResolver | 重构：从字典改为 Resource 查询 |
| `Core/Resolver/effect_factory.gd` | EffectFactory | 效果工厂（按 EffectData 创建实例） |
| `CustomResources/skill_data.gd` | SkillData | 重构：完整模板 |
| `CustomResources/effect_data.gd` | EffectData | 效果数据 Resource |
| `Scenes/UI/skill_token_ui.gd` | SkillTokenUI | 技能 Token 显示+拖拽 |
| `Scenes/UI/skill_token_ui.tscn` | — | Token 场景 |
| `Scenes/UI/skill_target_selector.gd` | SkillTargetSelector | 瞄准线 |
| `Data/Skills/*.tres` | — | 具体技能 .tres 资源文件 |

### 修改文件

| 文件路径 | 改动内容 |
|---------|---------|
| `CustomResources/card_data.gd` | 新增 card_type, description, art, tags 字段 |
| `Core/Pattern/pattern_types.gd` | 新增 STRAIGHT / FLUSH / FULL_HOUSE / FOUR_OF_A_KIND |
| `Core/Pattern/pattern_engine.gd` | 新增 5 张牌型识别算法 |
| `Global/events.gd` | 新增技能瞄准相关信号 |
| `Scenes/UI/hand_ui.gd` | 接入 SkillTokenUI 显示逻辑 |
| `Scenes/UI/battle_hud.gd` | 接入 SkillTokenUI + SkillTargetSelector |
| `Battle/player_controller.gd` | 重构出牌流程，接入新 SkillResolver |

---

## 七、推荐实施顺序

### Phase 1：数据层（2-3 天）

```
1.1 扩展 CardData 模板（新增字段）
1.2 扩展 PatternTypes 枚举
1.3 扩展 PatternEngine 算法（顺子/同花/葫芦/四条）
1.4 编写 PatternEngine 单元测试
```

### Phase 2：效果层（2-3 天）

```
2.1 创建 EffectBase 基类
2.2 实现具体 Effect 子类（6个）
2.3 创建 EffectData Resource 模板
2.4 创建 EffectFactory
2.5 编写 Effect 单元测试
```

### Phase 3：技能层（2-3 天）

```
3.1 重构 SkillData Resource 模板
3.2 创建具体技能 .tres 文件（~10个）
3.3 重构 SkillResolver（字典 → Resource 查询 + 效果流水线）
3.4 接入 PlayerController 出牌流程
3.5 编写技能结算集成测试
```

### Phase 4：交互层（3-4 天）

```
4.1 创建 SkillTokenUI 场景和脚本
4.2 实现 Token 显示/隐藏逻辑（监听 pattern_updated）
4.3 实现 Token 拖拽交互（参考教程 card_state_machine）
4.4 创建 SkillTargetSelector（瞄准线）
4.5 接入 BattleHUD 布局
4.6 端到端测试：选牌→Token显示→拖拽→释放→结算
```

### Phase 5：打磨（1-2 天）

```
5.1 补 Tween 抽牌/弃牌动画
5.2 技能释放特效/音效
5.3 卡牌显示改进（显示花色图标+点数+描述）
5.4 整体流程测试与 Bug 修复
```

---

## 八、关键设计决策（需确认）

| # | 问题 | 建议默认值 | 备注 |
|---|------|----------|------|
| 1 | 顺子中 A 可作 1 和 14 ？ | 是（A-2-3-4-5 和 10-J-Q-K-A 都合法） | 影响识别算法 |
| 2 | 同花需要恰好 5 张还是 ≥5 张 ？ | 恰好 5 张 | 避免 6 张同花的歧义 |
| 3 | 牌型识别是"精确匹配"还是"最佳匹配"？ | 精确匹配（选多少张就识别多少张） | 玩家自行决定选几张 |
| 4 | 葫芦是否需要 5 张 ？ | 是（3+2=5 张） | 标准扑克规则 |
| 5 | 治疗效果的具体实现 ？ | 弃牌堆底 N 张洗入就绪牌堆底 | 匹配"牌堆即生命"设计 |
| 6 | 护甲系统何时引入 ？ | Demo 0.3 引入 | 作为 BlockEffect 的载体 |
| 7 | 每回合非单张牌型限制几次 ？ | 1 次 | 与设计文档一致 |
| 8 | 是否保留当前按钮交互同时新增 Token 拖拽？ | 是（兼容） | Token 是新增入口，旧按钮可保留为快捷键 |

---
---

# Phase 1 详细实施步骤

> 范围：数据层扩展 — CardData 模板 + PatternTypes 枚举 + PatternEngine 算法 + 单元测试
> 预估：2-3 天
> 前置条件：Demo 0.2.x 代码风格调整已完成

---

## 步骤 1.1：扩展 CardData 模板

**文件**：`CustomResources/card_data.gd`

### 1.1.1 新增 CardType 枚举

在文件顶部 `enum Suit` 之后添加：

```gdscript
enum CardType {
    NORMAL,           # 普通数字牌 (A-10)
    PASSIVE_HOLD,     # 持有型 JQK：在牌库时持续生效
    PASSIVE_TRIGGER,  # 被动触发型 JQK：作为非单张牌型一部分时触发额外效果
    ACTIVE,           # 主动型 JQK：单张打出时可触发替代技能
    JOKER,            # 双王：角色专属奥义（V2）
}
```

### 1.1.2 新增 @export 字段

在 `"Card Attributes"` 分组中追加：

```gdscript
@export var card_type: CardType = CardType.NORMAL
```

新增 `"Card Visuals"` 分组字段：

```gdscript
@export_group("Card Visuals")
@export var display_name: String
@export_multiline var description: String    # 效果描述文本
@export var art: Texture                     # 牌面素材/插画
```

新增 `"Card Tags"` 分组（预留）：

```gdscript
@export_group("Card Tags")
@export var tags: PackedStringArray = []       # 标签（如 "fire", "heal"）
@export var special_skill_id: String = ""      # JQK 专属技能关联 ID
```

### 1.1.3 新增辅助方法

```gdscript
func is_normal() -> bool:
    return card_type == CardType.NORMAL

func is_jqk() -> bool:
    return card_type in [CardType.PASSIVE_HOLD, CardType.PASSIVE_TRIGGER, CardType.ACTIVE]

func is_joker() -> bool:
    return card_type == CardType.JOKER

func is_face_card() -> bool:
    return rank >= 11 and rank <= 13
```

### 1.1.4 修改现有代码适配

- `BattleController.start_battle()` 中创建测试牌组时，给每张牌设置 `card_type = CardType.NORMAL`（默认值已满足，无需改动）
- 确认 `get_short_text()` 仍正常工作

### 1.1.5 验证标准

- [ ] 新增字段在编辑器 Inspector 中可见且可编辑
- [ ] 已有代码（HandUI、CardUI、PlayerController）正常运行不报错
- [ ] `card_type` 默认值为 `NORMAL`，不影响现有 40 张数字牌

---

## 步骤 1.2：扩展 PatternTypes 枚举

**文件**：`Core/Pattern/pattern_types.gd`

### 1.2.1 扩展 Type 枚举

将现有枚举替换为：

```gdscript
enum Type {
    INVALID,
    SINGLE,            # 单张（1张）
    PAIR,              # 对子（2张同点数）
    THREE_OF_A_KIND,   # 三条（3张同点数）
    STRAIGHT,          # 顺子（5张点数连续）
    FLUSH,             # 同花（5张同花色）
    FULL_HOUSE,        # 葫芦（3张同点数 + 2张同点数）
    FOUR_OF_A_KIND,    # 四条（4张同点数）
}
```

### 1.2.2 扩展 to_text() 方法

```gdscript
static func to_text(pattern_type: Type) -> String:
    match pattern_type:
        Type.SINGLE:
            return "单张"
        Type.PAIR:
            return "对子"
        Type.THREE_OF_A_KIND:
            return "三条"
        Type.STRAIGHT:
            return "顺子"
        Type.FLUSH:
            return "同花"
        Type.FULL_HOUSE:
            return "葫芦"
        Type.FOUR_OF_A_KIND:
            return "四条"
        _:
            return "无效牌型"
```

### 1.2.3 新增优先级查询方法（用于 UI 排序展示）

```gdscript
# 牌型强度优先级（数值越高越强）
static func get_priority(pattern_type: Type) -> int:
    match pattern_type:
        Type.FOUR_OF_A_KIND:   return 7
        Type.FULL_HOUSE:       return 6
        Type.FLUSH:            return 5
        Type.STRAIGHT:         return 4
        Type.THREE_OF_A_KIND:  return 3
        Type.PAIR:             return 2
        Type.SINGLE:           return 1
        _:                     return 0
```

### 1.2.4 验证标准

- [ ] 枚举新增值不影响已有代码（MVP 的 SINGLE / PAIR / THREE_OF_A_KIND 数值不变）
- [ ] `to_text()` 覆盖所有新牌型
- [ ] 已有 `SkillResolver` 中的 `SKILL_DATABASE` 引用不报错（字典 key 使用旧枚举值）

---

## 步骤 1.3：扩展 PatternEngine 识别算法

**文件**：`Core/Pattern/pattern_engine.gd`

### 1.3.1 新增辅助函数

在文件末尾添加以下辅助方法：

```gdscript
# 按点数分组计数 → { rank: count }
func _count_by_rank(cards: Array) -> Dictionary:
    var counts := {}
    for c in cards:
        var card := c as CardData
        if not card:
            continue
        if not counts.has(card.rank):
            counts[card.rank] = 0
        counts[card.rank] += 1
    return counts


# 检查是否全部同花色
func _is_flush(cards: Array) -> bool:
    if cards.size() < 2:
        return false
    var first := cards[0] as CardData
    if not first:
        return false
    for c in cards:
        var card := c as CardData
        if not card or card.suit != first.suit:
            return false
    return true


# 检查是否为顺子（5张点数连续）
# 规则：A 可作 1（A-2-3-4-5）也可作 14（10-J-Q-K-A）
func _is_straight(cards: Array) -> bool:
    if cards.size() != 5:
        return false

    var ranks: Array[int] = []
    for c in cards:
        var card := c as CardData
        if not card:
            return false
        ranks.append(card.rank)
    ranks.sort()

    # 检查标准连续：如 [3,4,5,6,7]
    if _is_consecutive(ranks):
        return true

    # 检查 A 作高牌：[1,10,11,12,13] → 视为 [10,11,12,13,14]
    if ranks[0] == 1 and ranks[1] == 10:
        var high_ranks: Array[int] = [10, 11, 12, 13, 14]
        var sorted_rest := ranks.slice(1)
        sorted_rest.sort()
        if sorted_rest == [10, 11, 12, 13]:
            return true

    return false


# 检查数组是否连续递增（步长=1）
func _is_consecutive(sorted_ranks: Array[int]) -> bool:
    for i in range(1, sorted_ranks.size()):
        if sorted_ranks[i] != sorted_ranks[i - 1] + 1:
            return false
    return true


# 检查是否为葫芦（3+2）
func _is_full_house(cards: Array) -> bool:
    if cards.size() != 5:
        return false
    var counts := _count_by_rank(cards)
    var values := counts.values()
    values.sort()
    return values == [2, 3]


# 检查是否为四条
func _is_four_of_a_kind(cards: Array) -> bool:
    if cards.size() != 4:
        return false
    var counts := _count_by_rank(cards)
    var values := counts.values()
    values.sort()
    return 4 in values
```

### 1.3.2 重构 detect() 主函数

将现有 `detect()` 替换为：

```gdscript
func detect(cards: Array) -> PatternTypes.Type:
    if cards.is_empty():
        return PatternTypes.Type.INVALID

    match cards.size():
        1:
            return PatternTypes.Type.SINGLE
        2:
            if _is_same_rank(cards):
                return PatternTypes.Type.PAIR
            return PatternTypes.Type.INVALID
        3:
            if _is_same_rank(cards):
                return PatternTypes.Type.THREE_OF_A_KIND
            return PatternTypes.Type.INVALID
        4:
            if _is_four_of_a_kind(cards):
                return PatternTypes.Type.FOUR_OF_A_KIND
            return PatternTypes.Type.INVALID
        5:
            return _detect_five_cards(cards)
        _:
            return PatternTypes.Type.INVALID


# 5张牌的牌型识别（按优先级从高到低）
func _detect_five_cards(cards: Array) -> PatternTypes.Type:
    var is_flush_result := _is_flush(cards)
    var is_straight_result := _is_straight(cards)

    # 葫芦（优先级高于同花和顺子）
    if _is_full_house(cards):
        return PatternTypes.Type.FULL_HOUSE

    # 同花（优先级高于顺子）
    if is_flush_result:
        return PatternTypes.Type.FLUSH

    # 顺子
    if is_straight_result:
        return PatternTypes.Type.STRAIGHT

    return PatternTypes.Type.INVALID
```

### 1.3.3 验证标准

- [ ] 1-3 张牌的识别行为与 MVP 完全一致（回归测试）
- [ ] 4 张同点数 → FOUR_OF_A_KIND
- [ ] 5 张 3+2 → FULL_HOUSE
- [ ] 5 张同花色 → FLUSH
- [ ] 5 张连续点数 → STRAIGHT
- [ ] A-2-3-4-5 → STRAIGHT ✓
- [ ] 10-J-Q-K-A → STRAIGHT ✓
- [ ] 2-3-4-5-7 → INVALID
- [ ] 同花+顺子同时满足 → 当前返回 FLUSH（Demo 0.3 不区分同花顺）
- [ ] 4张不同点数 → INVALID
- [ ] 5张既不顺也不同花也不葫芦 → INVALID

---

## 步骤 1.4：编写/扩展单元测试

**文件**：`tests/test_pattern_engine.gd`

### 1.4.1 完整测试用例

将现有测试文件替换为以下完整版本：

```gdscript
extends SceneTree

const PatternEngineScript := preload("res://Core/Pattern/pattern_engine.gd")
const PatternTypesScript := preload("res://Core/Pattern/pattern_types.gd")
const CardDataScript := preload("res://CustomResources/card_data.gd")


func _init() -> void:
    print("[test_pattern_engine] ====== 开始 ======")

    var engine := PatternEngineScript.new()
    var pass_count := 0
    var fail_count := 0

    # --- 回归测试（MVP 已有） ---
    pass_count += _assert_eq("空数组", engine.detect([]), PatternTypesScript.Type.INVALID)
    pass_count += _assert_eq("单张", engine.detect([_c(7, 0)]), PatternTypesScript.Type.SINGLE)
    pass_count += _assert_eq("对子", engine.detect([_c(9, 1), _c(9, 2)]), PatternTypesScript.Type.PAIR)
    pass_count += _assert_eq("三条", engine.detect([_c(12, 0), _c(12, 1), _c(12, 3)]), PatternTypesScript.Type.THREE_OF_A_KIND)
    pass_count += _assert_eq("2张不同点数=INVALID", engine.detect([_c(3, 0), _c(5, 1)]), PatternTypesScript.Type.INVALID)
    pass_count += _assert_eq("3张不同点数=INVALID", engine.detect([_c(3, 0), _c(5, 1), _c(7, 2)]), PatternTypesScript.Type.INVALID)

    # --- 四条 ---
    pass_count += _assert_eq("四条", engine.detect([_c(8, 0), _c(8, 1), _c(8, 2), _c(8, 3)]), PatternTypesScript.Type.FOUR_OF_A_KIND)
    pass_count += _assert_eq("4张非同点数=INVALID", engine.detect([_c(8, 0), _c(8, 1), _c(8, 2), _c(7, 3)]), PatternTypesScript.Type.INVALID)

    # --- 顺子 ---
    pass_count += _assert_eq("顺子(3-7)", engine.detect([_c(3, 0), _c(4, 1), _c(5, 2), _c(6, 3), _c(7, 0)]), PatternTypesScript.Type.STRAIGHT)
    pass_count += _assert_eq("顺子(A低: A-5)", engine.detect([_c(1, 0), _c(2, 1), _c(3, 2), _c(4, 3), _c(5, 0)]), PatternTypesScript.Type.STRAIGHT)
    pass_count += _assert_eq("顺子(A高: 10-A)", engine.detect([_c(10, 0), _c(11, 1), _c(12, 2), _c(13, 3), _c(1, 0)]), PatternTypesScript.Type.STRAIGHT)
    pass_count += _assert_eq("非顺子(2-5+7)", engine.detect([_c(2, 0), _c(3, 1), _c(4, 2), _c(5, 3), _c(7, 0)]), PatternTypesScript.Type.INVALID)

    # --- 同花 ---
    pass_count += _assert_eq("同花(全黑桃)", engine.detect([_c(2, 0), _c(5, 0), _c(8, 0), _c(10, 0), _c(13, 0)]), PatternTypesScript.Type.FLUSH)
    pass_count += _assert_eq("非同花(混花色)", engine.detect([_c(2, 0), _c(5, 0), _c(8, 0), _c(10, 1), _c(13, 0)]), PatternTypesScript.Type.INVALID)

    # --- 葫芦 ---
    pass_count += _assert_eq("葫芦(3+2)", engine.detect([_c(7, 0), _c(7, 1), _c(7, 2), _c(4, 3), _c(4, 0)]), PatternTypesScript.Type.FULL_HOUSE)
    pass_count += _assert_eq("葫芦(2+3顺序)", engine.detect([_c(4, 0), _c(4, 1), _c(7, 2), _c(7, 3), _c(7, 0)]), PatternTypesScript.Type.FULL_HOUSE)

    # --- 同花顺 → 当前返回 FLUSH（优先级设计：FULL_HOUSE > FLUSH > STRAIGHT）---
    pass_count += _assert_eq("同花顺→返回FLUSH", engine.detect([_c(3, 0), _c(4, 0), _c(5, 0), _c(6, 0), _c(7, 0)]), PatternTypesScript.Type.FLUSH)

    # --- 边界 ---
    pass_count += _assert_eq("6张=INVALID", engine.detect([_c(1,0), _c(2,0), _c(3,0), _c(4,0), _c(5,0), _c(6,0)]), PatternTypesScript.Type.INVALID)

    # --- 结果 ---
    var total := pass_count + fail_count
    print("[test_pattern_engine] ====== 结束 ======")
    print("[test_pattern_engine] 通过: %d / %d" % [pass_count, total])
    if fail_count > 0:
        print("[test_pattern_engine] 失败: %d" % fail_count)
        quit(1)
    else:
        print("[test_pattern_engine] ALL PASS")
        quit(0)


# --- 工具函数 ---

func _c(rank: int, suit: int) -> CardData:
    var card := CardDataScript.new()
    card.rank = rank
    card.suit = suit
    card.id = "%d_%d" % [suit, rank]
    return card


func _assert_eq(label: String, actual, expected) -> int:
    if actual == expected:
        print("  ✓ %s" % label)
        return 1
    else:
        print("  ✗ %s: expected %s, got %s" % [label, str(expected), str(actual)])
        return 0
```

### 1.4.2 运行方式

```bash
godot --headless --script tests/test_pattern_engine.gd
```

### 1.4.3 验证标准

- [ ] 全部测试用例 PASS（退出码 0）
- [ ] 回归用例（单张/对子/三条）行为不变
- [ ] 新增用例覆盖所有新牌型的正例和反例
- [ ] 同花顺暂归类为 FLUSH（符合优先级设计）

---

## 步骤 1.5：更新已有引用（兼容性修复）

### 1.5.1 SkillResolver 兼容检查

**文件**：`Core/Resolver/skill_resolver.gd`

当前 `SKILL_DATABASE` 使用旧枚举值作为 key，新增枚举不影响已有值（Godot 枚举追加不改变已有值的整数编号）。无需修改——但需确认运行时无报错。

### 1.5.2 PlayerController 兼容检查

**文件**：`Battle/player_controller.gd`

- `non_single_used_this_turn` 逻辑：`pattern_type != PatternTypes.Type.SINGLE` — 新牌型自动被归入"非单张"，行为正确。
- 无需修改。

### 1.5.3 PatternHintUI 兼容检查

**文件**：`Scenes/UI/pattern_hint_ui.gd`

- 使用 `PatternTypes.to_text()`，已在步骤 1.2 中扩展覆盖。
- 无需修改。

### 1.5.4 BattleController 测试牌组

**文件**：`Battle/battle_controller.gd`

当前测试牌组创建 40 张普通牌（4花色 × 1-10）。新增的 `card_type` 字段默认为 `NORMAL`，无需修改。

但建议在此验证 rank 11-13（JQK）是否需要加入测试牌组。Demo 0.3 暂保持 40 张不变（JQK 在具体技能实现阶段再引入）。

### 1.5.5 验证标准

- [ ] 游戏在 Godot 编辑器中正常启动
- [ ] 选 2 张同点数牌 → 显示"对子"
- [ ] 选 3 张同点数牌 → 显示"三条"
- [ ] 单元测试全部 PASS

---

## Phase 1 完成检查清单

| # | 检查项 | 状态 |
|---|--------|------|
| 1 | `CardData` 新增 `CardType` 枚举 + `card_type` / `description` / `art` / `tags` 字段 | ☐ |
| 2 | `CardData` 新增 `is_normal()` / `is_jqk()` / `is_face_card()` 辅助方法 | ☐ |
| 3 | `PatternTypes.Type` 扩展至 7 种牌型 | ☐ |
| 4 | `PatternTypes.to_text()` 覆盖所有新牌型 | ☐ |
| 5 | `PatternTypes.get_priority()` 新增 | ☐ |
| 6 | `PatternEngine.detect()` 支持 4 张（四条）+ 5 张（葫芦/同花/顺子）识别 | ☐ |
| 7 | `PatternEngine` 新增辅助函数（`_count_by_rank` / `_is_flush` / `_is_straight` / `_is_consecutive` / `_is_full_house` / `_is_four_of_a_kind`） | ☐ |
| 8 | 单元测试 20+ 用例全部 PASS | ☐ |
| 9 | 已有功能回归无报错（启动游戏 + 出牌流程） | ☐ |
| 10 | 所有新代码符合 `sts-godot-style` skill 规范 | ☐ |
