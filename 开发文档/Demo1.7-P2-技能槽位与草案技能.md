# Demo 1.7 P2 — 技能槽位与草案技能

> 状态：**P2 完成**（P3：商店系统）
> 验证：`import all --dry` 全表 0 差异；27/27 测试通过
> 上游：`Demo1.7-P1-卡牌数据地基.md`、`Demo1.6.md`

---

## 1. 这次改了什么

| 类别 | 变更 |
|---|---|
| 技能槽位 | `CharacterStats.skill_slots` 成为唯一事实来源；`skills` 由它派生 |
| 存档 | 新增 `skill_slots: {slot: skill_id}`；旧存档只有 `skills` 数组时按槽位顺序回填 |
| 运行时 API | `set_skill_slot(slot, skill)` / `replace_skill(old, new)` / `remove_skill(skill)` |
| 战斗生效 | `set_skill_slot` 后调用 `SkillResolver.configure(stats.skill_slots)` 立即刷新 |
| 控制台 | 新增 `LearnSkill <槽位> <技能id>` |
| 草案技能 | 10 个技能写入 `skills.csv` / `skill_effects.csv`（未绑定槽位） |
| 技能总数 | 25 → **35** |

---

## 2. 技能槽位

### 2.1 数据结构

```gdscript
# CharacterStats
var skill_slots: Dictionary = {}   # { "PAIR": Skill, "FLUSH": Skill, ... }
var skills: Array[Skill] = []      # 派生列表，= skill_slots.values()
```

槽位名：

- 牌型：`PAIR` / `STRAIGHT` / `FLUSH` / `THREE_OF_A_KIND` / `FULL_HOUSE` / `FOUR_OF_A_KIND` / `SINGLE`
- 花色：`SPADE` / `HEART` / `CLUB` / `DIAMOND`

### 2.2 存档格式

```json
"skill_slots": {
  "PAIR": "swift_strike",
  "STRAIGHT": "merlin_straight_dmg",
  "FLUSH": "merlin_flush_shield"
}
```

读档规则：

1. 有 `skill_slots` → 按 `{slot: skill_id}` 恢复。
2. 没有 `skill_slots`（旧存档）→ 保留 `init_from_data()` 的槽位顺序，把 `skills` 数组按顺序回填。
3. `skills` 仅作为派生列表/旧存档兼容，不再作为事实来源。

### 2.3 API

```gdscript
stats.set_skill_slot("PAIR", swift_strike)   # 返回 bool
stats.replace_skill(old_skill, new_skill)    # 找到旧技能所在槽位并替换
stats.remove_skill(skill)                    # 清空对应槽位
```

> `add_skill(skill)` 已弃用：技能必须绑定槽位才能进入 `SkillResolver`。

### 2.4 控制台

```text
LearnSkill PAIR swift_strike
LearnSkill FLUSH pierce
```

装配后会立即刷新本场战斗的技能表，可以马上用 `Skill <id> [目标]` 验证。

---

## 3. 新增 10 个草案技能

| id | 名称 | 牌型 / 目标 | 实现 | 稀有度 |
|---|---|---|---|---|
| `swift_strike` | 迅击 | Pair / 单体敌人 | `damage 7` | Common |
| `bulwark` | 壁垒 | Three Of A Kind / 自身 | `block 8` | Common |
| `venom_lance` | 毒矛 | Pair / 单体敌人 | `apply_status poison 3` | Common |
| `focus_draw` | 专注 | Straight / 自身 | `draw 2` | Common |
| `pierce` | 穿刺 | Flush / 单体敌人 | `damage 5` + `ignore_block` | Uncommon |
| `battle_trance` | 战斗恍惚 | Full House / 自身 | `draw 2` + `vigor 2` | Uncommon |
| `purge` | 净化 | Straight / 自身 | `cleanse(self/negative/全部)` + `block 4` | Uncommon |
| `overkill` | 过量击杀 | Flush / 单体敌人 | `damage 6` → `conditional(target_dead)` → `draw 2` | Rare |
| `last_stand` | 背水一战 | Four Of A Kind / 全体 | `conditional(info.damage_taken_this_turn > 0)` → 12 / 6 | Rare |
| `suit_combo` | 同花连击 | Flush / 单体敌人 | `conditional(q.played_suit(...))` → 10+易伤 / 6 | Rare |

### 3.1 关于「背水一战」

草案原文是「自身生命低于 1/3 → 12 点」，但本作玩家侧 `LifeComponent.current_hp` **不会随战斗受伤下降**（受伤实际是弃牌/销毁牌），所以 `info.caster_hp` 永远等于最大值。

落地时改为：

```text
info.damage_taken_this_turn > 0
```

即「本回合受到过伤害 → 12 点，否则 6 点」。这个事实由 `BattleLog` 记录，是活的。

---

## 4. 验证

```powershell
$GD = "D:\En\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"

& $GD --headless --path "D:\Creation\WvsC" --quit-after 3000 "res://tests/test_skill_slots.tscn"
& $GD --headless --path "D:\Creation\WvsC" --quit-after 5000 "res://tools/csv_cli.tscn" -- import all --dry
```

新增测试 `tests/test_skill_slots.tscn` 覆盖：

- 初始 10 槽位
- `set_skill_slot` → `skills` / `SkillResolver` 同步
- 存档/读档恢复 `skill_slots`
- 旧存档只有 `skills` 时按槽位顺序回填
- `replace_skill` / `remove_skill`
- 10 个草案技能结构
- 控制台 `LearnSkill`

---

## 5. 已知限制

1. 10 个草案技能**未绑定任何槽位**，P2 阶段只能通过控制台 `LearnSkill` 或测试使用；P3 商店负责正式获取。
2. `SkillResolver.configure()` 每次战斗开始都会从 `skill_slots` 重建，所以商店替换槽位后不需要额外保存战斗内状态。
3. `last_stand` 不再使用 HP 条件；如果以后实装真正的玩家 HP 伤害系统，可以改回 `info.caster_hp * 3 <= info.caster_max_hp`。
4. 技能价格由 `Skill.rarity` 决定；P3 商店会复用 `ShopPricing`（卡牌与技能用同一套稀有度价格）。
