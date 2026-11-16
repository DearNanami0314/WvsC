# Demo 1.7.3 — 天气与场地系统

> 状态：**E1-E5 已实现**
> 验证：**31/31 测试通过**，CSV 全量往返 **0 差异**
> 默认：天气 **宁静**（`serenity`），场地 **虚空**（`void`）

---

## 1. 规则

- 同时只有 **1 个天气 + 1 个场地**。
- 新环境替换旧环境；同 ID 默认刷新 duration。
- 常态环境（宁静 / 虚空）永远存在，不参与计时。
- 非默认环境自然结束后 **回到常态**，而不是变成空。
- 被另一个环境替换时，**不触发**“回到常态”。
- 持续计时：
  - 战斗内：完整一轮（玩家回合 + 敌方回合）-1
  - 战斗外：每翻出 1 张塔罗牌 -1
- 跨战斗保留，写入 `RunState.environment`。

状态示例：

```text
宁静 --设置 雨(3)--> 雨(3) --tick×3--> 宁静
宁静 --设置 雨(3)--> 雨(3) --设置 烈日(4)--> 烈日(4) --tick×4--> 宁静
```

---

## 2. 数据

### 2.1 `environments.csv`

| 列 | 含义 |
|---|---|
| `id` | 环境 id（也是 `.tres` 文件名） |
| `kind` | `Weather` / `Field` |
| `display_name` | 显示名 |
| `description` | 描述 |
| `icon` | 图标路径（可空） |
| `default_duration` | 默认持续；-1 = 无限 |
| `is_default` | 是否常态（宁静/虚空） |
| `modifiers` | JSON 数值修正 |

当前占位数据：

- 天气：`serenity`（宁静）+ `weather_1` … `weather_8`（天气1~8）
- 场地：`void`（虚空）+ `field_2` … `field_8`（场地2~8）

### 2.2 触发器

```text
environment_triggers.csv          # environment_id, order, event, condition
environment_trigger_effects.csv   # environment_id, trigger_order, parent, slot, effect...
```

支持事件：

```text
ROUND_START / ROUND_END
CARD_PLAYED / SKILL_USED
DAMAGE_DEALT / DAMAGE_TAKEN
ENVIRONMENT_APPLIED / ENVIRONMENT_EXPIRED / ENVIRONMENT_REVERTED
```

### 2.3 `modifiers` 支持键

```json
{
  "damage_multiplier_by_type": {"poison": 1.5, "burn": 0.5},
  "heal_bonus": 1,
  "block_bonus": 2,
  "draw_bonus": 1,
  "status_stacks_bonus": 1
}
```

---

## 3. 运行时

| 文件 | 职责 |
|---|---|
| `Core/Environment/environment_state.gd` | 持久状态、设置/替换/刷新/延长、tick、存档 |
| `Core/Environment/battle_environment.gd` | 战斗内 tick、数值修正、事件触发器 |
| `Core/Environment/environment_library.gd` | 按 id 查环境、查常态 |
| `CustomResources/environment_data.gd` | 环境配置 |
| `CustomResources/environment_trigger.gd` | 触发器配置 |
| `RunState.environment_state` | 跨战斗持久状态 |

初始状态：

```gdscript
environment = {
    "weather": {"id": "serenity", "remaining": -1, "source": "default"},
    "field":   {"id": "void",     "remaining": -1, "source": "default"},
}
```

---

## 4. 接入点

### 技能 / 效果

效果别名：

```csv
set_environment
set_weather
set_field
```

参数：

```json
{"environment_id":"weather_1","duration":3,"mode":"replace"}
```

`mode`: `replace` / `refresh` / `extend`。

### 塔罗 / 事件

`StatEffect` 新增：

```gdscript
set_weather: EnvironmentData
set_field: EnvironmentData
environment_duration: int = -2
environment_mode: String = "replace"
```

塔罗牌 `on_reveal_effect` / 事件选项可以直接挂。

### 战斗配置

`BattleConfig` 新增：

```gdscript
initial_weather: EnvironmentData
initial_field: EnvironmentData
```

战斗开始时应用。

### 条件查询

```text
info.weather_id / info.weather_remaining
info.field_id / info.field_remaining
q.weather_is("weather_1")
q.field_is("field_2")
```

---

## 5. UI

`Scenes/UI/environment_hud.tscn` 已加入 `battle.tscn`：

```text
天气：weather_1（剩余 2 轮）
场地：void（常态）
```

`EnvironmentHUD` 监听 `Events.environment_changed` 实时刷新。

---

## 6. 测试

`tests/test_environment` 覆盖：

- 默认宁静 / 虚空
- 默认不 tick
- 设置 / tick / 自然结束回默认
- 替换不回默认
- 刷新 / 延长
- 存档
- 数值修正
- 条件查询
- 触发器（round_start 加护甲）
- 完整轮 tick

全量：**31/31 通过**。

---

## 7. 已知限制 / 下一步

1. 天气1~8 / 场地2~8 目前是**空占位**，没有 modifiers / triggers。
2. 触发器表为空，E6 内容阶段再填。
3. 图标为空，UI 目前只显示文字。
4. `damage_multiplier_by_type` 是全局倍率，暂不区分敌我。
5. 塔罗/战斗节点尚未配置具体天气/场地内容。
6. 休息区默认不清除环境；如需要再加规则。
