# Demo 1.8-P3 — 共享时间轴与「混沌因子」（设计 + 实施记录）

> **状态**：已实施（2026-11-17）
> **基线**：1.8-P2（34/34 测试）
> **范围**：共享 12 格时间轴、混沌因子词条、时间/技能推进、玩家影响效果、UI
> **非目标**：多里程碑、二阶段重做、时间轴内容数值

---

## 0. 一页结论

- 时间轴从「每个怪独立倒计时」改为**一条战斗内共享的 12 格时间轴**。
- 只有带 **「混沌因子」** 词条的怪物，才会在轴上有 token。
- 推进来源只有两种：
  1. **一轮结束**：所有怪物行动完之后，所有 token -1。
  2. **敌方非单张技能造成实际伤害**：每个技能只算一次，所有 token -1。
- 玩家非单张技能**不推进**。
- token 到 0：该怪的**时间轴技能**立即执行（等当前效果栈为空），然后 token 回到自己的起点。
- 玩家有一个 `adjust_time_bar` 效果，可对整条轴 advance / delay / pause / reset。
- 暂停期间，轮末 tick 和敌方技能推进都停止。
- 二阶段保持现状；原来的 `phase_two_time_bar_growth` 改为该 token 的额外轮末推进。
- Boss 与祭司已经直接挂上「混沌因子」词条。

---

## 1. 模型

```text
共享时间轴：长度固定 12
  ├─ 只有「混沌因子」怪物有 token
  ├─ token 起点 = trait params.start（默认 12，可小于 12）
  ├─ 一轮结束：所有 token -1
  ├─ 敌方非单张技能实际伤害：该技能只算一次 → 所有 token -1
  ├─ token 到 0 → 排队时间轴技能 → token 回到起点
  └─ 效果栈为空 → 立即执行排队技能
```

多个 token 同时到 0：**位置更低（更接近 0）的先触发**；位置相同按注册顺序。

---

## 2. 规则与边界

### 2.1 谁有 token

- 只有 `EnemyTraitComponent` 中存在 `time_axis` handler 的怪物。
- 其他怪物（包括小怪）**没有 token**，但它们的非单张技能仍然推进所有 token。
- 注册时读取：
  - `trait params.start`（默认 12）
  - `trait params.skill_id`
  - 缺省回退到 `EnemyData.time_bar_start / time_bar_skill_id`

### 2.2 时间推进

- 在 `_start_enemy_turn_sequence()` 所有敌人行动完之后：
  - `time_axis.advance_round_end()`
  - `flush_time_axis_triggers()`
  - 然后进入玩家回合。
- 每个 token 基础 -1；二阶段 token 额外 -`phase_two_time_bar_growth`。
- `time_bar_tick` 字段保留但不再用于共享轴。

### 2.3 伤害推进

- 只统计**敌方**非单张技能造成的**实际伤害**（`final_amount > 0`）。
- 单张技能不算；时间轴触发技能（`pattern_type = INVALID`）不算。
- 一个技能无论几段伤害/AOE，只推进一次。
- 单体技能也推进**所有** token。
- 玩家非单张技能不推进。
- 实现：`EnemyController._execute_skill()` 开启技能伤害窗口，累计 `damage_dealt` 的 `final_amount`；结算完后 `time_axis.advance(1)`。

### 2.4 到点触发

- token 到 0：`queue_time_axis_skill(skill_id)`，token 立即回到起点。
- 触发技能**不直接插入当前效果栈**，而是等当前效果栈为空后执行：
  - 敌方每个计划技能结算完；
  - 一轮结束 tick 之后；
  - 玩家技能/效果链结算完（玩家效果推进时）。
- 这样不会把时间轴技能插进当前技能的中途，也不会和玩家受伤选择抢流程。
- 敌人死亡后，排队的触发技能会被跳过。

### 2.5 暂停

- `pause(rounds)`：全局暂停 N 轮。
- 暂停期间：
  - 轮末 tick 被跳过；
  - 敌方技能伤害推进也被跳过；
  - 轮末会消耗 1 轮暂停计数。
- 玩家效果 `pause` 可以设置。

### 2.6 玩家效果

`adjust_time_bar`（作用于整条轴的所有 token）：

| mode | 行为 |
|---|---|
| `advance` | 所有 token -amount |
| `delay` | 所有 token +amount，不超过各自起点 |
| `pause` | 全局暂停 amount 轮 |
| `reset` | 所有 token 回到起点 |

---

## 3. 数据

### 3.1 新词条

`Design/Tables/enemy_traits/enemy_traits.csv`：

```csv
chaos_factor,混沌因子,时间乱流中的混沌因子；敌方非单张行动推动时间轴，抵达终点时行动。,,time_axis
```

### 3.2 Boss / 祭司挂词条

`enemies.csv` 的 `traits` JSON：

```json
boss_tentacle:  [{"id":"chaos_factor","start":12,"skill_id":"boss_mind_blast"}]
fanatic_priest: [{"id":"chaos_factor","start":10,"skill_id":"priest_time_blast"}]
```

- Boss token 起点 12，祭司 10（先到先动）。
- 轴长度固定 12，起点不能超过 12。

### 3.3 旧的 `time_bar_*` 字段

- `time_bar_start/tick/skill_id` 保留用于兼容/回退。
- `time_bar_tick` 不再参与共享轴。
- `phase_two_time_bar_growth` 作为该 token 的额外轮末推进。

---

## 4. 实现文件

### 新增

| 文件 | 说明 |
|---|---|
| `Core/Combat/time_axis.gd` | 共享时间轴（注册/推进/暂停/reset/待触发） |
| `Core/Traits/handlers/time_axis_trait.gd` | 混沌因子 handler（读取 start/skill） |
| `Core/Effects/adjust_time_bar_effect.gd` | 玩家影响时间轴 |
| `tests/test_time_axis.gd/.tscn` | 回归测试 |

### 修改

- `Core/Traits/enemy_trait_component.gd`：注册 `time_axis` handler；`get_time_axis_config()`
- `Battle/enemy_controller.gd`：token 状态、技能伤害窗口、触发队列、二阶段额外推进
- `Battle/battle_controller.gd`：创建共享轴、注册 token、轮末 -1、flush、移除旧伤害推进
- `Battle/player_controller.gd`：玩家技能结束后 flush
- `Scenes/Battle/global_time_bar_ui.gd`：固定 12 格、所有 token、下一次触发摘要
- `addons/csv_tres/core/csv_schema.gd`：`adjust_time_bar` 别名
- `Design/Tables/enemy_traits/enemy_traits.csv`：+ 混沌因子
- `Design/Tables/enemies/enemies.csv`：Boss/祭司 traits

---

## 5. 验证

```text
测试：35 / 35 ALL PASS（新增 test_time_axis）
CSV：enemy_traits 10 / enemies 4
     import all --dry：全部 0 新增 / 0 修改 / 0 删除
```

`test_time_axis` 覆盖：

- 混沌因子数据 / Boss/祭司起点
- 共享轴推进、到点复位、排队
- 轮末 -1、延迟、reset、暂停
- 二阶段额外推进
- 敌方非单张技能实际伤害推进；单张/触发技能不推进
- 到点技能在效果栈为空后立即执行（用祭司祈祷 +2 护甲验证）
- 玩家效果 advance/delay/pause/reset

---

## 6. 已知限制

- 单阈值：每个混沌因子怪物只有一个时间轴技能；多里程碑按设计暂不做。
- 轴长度固定 12；没有按战斗配置改长度。
- `time_bar_tick` 不再生效；共享轴固定轮末 -1。
- 二阶段没有做完整局内转阶段（HP/词条/技能替换），按现状保留 tick 加速，改为额外推进。
- UI 只显示当前位置和下一次技能名，没有在轴上画阈值刻度。
