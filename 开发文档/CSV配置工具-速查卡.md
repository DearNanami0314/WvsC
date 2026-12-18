# CSV 配置工具 — 速查卡

> 改内容只改 CSV；`.tres` 由工具生成，**不要手改**。CSV 必须存 **UTF-8**。`Design/.gdignore` 不能删。

## 一、常用命令

```bash
godot --headless --path . res://tools/csv_cli.tscn -- export all          # .tres → CSV
godot --headless --path . res://tools/csv_cli.tscn -- import all --dry    # 预览
godot --headless --path . res://tools/csv_cli.tscn -- import all          # CSV → .tres（并生成注册表）
godot --headless --path . res://tools/csv_cli.tscn -- registry            # 只生成注册表
godot --headless --path . res://tools/node_csv_cli.tscn -- export          # 节点 .tres → 分类型 CSV
godot --headless --path . res://tools/node_csv_cli.tscn -- import --apply  # 分类型 CSV → nodes/<type>/
godot --headless --path . res://tools/node_index_cli.tscn                  # 重新生成节点索引
```

编辑器：**项目设置 → 插件 → 启用 `CSV ↔ TRES`** → 底部面板「CSV ↔ TRES」有 导出 / 导入 / 生成注册表 + Dry-run。

日常流程：**改 CSV → `import --dry` 看条数 → `import` → 跑测试**。

## 二、目录（`Design/Tables/`，每张主表一个文件夹）

| 表 | 文件 | 用途 |
|---|---|---|
| 怪物 | `enemies/enemies.csv` | 一只怪一行（威势/技能/时间条/二阶段） |
| 怪物技能 | `enemy_skills/enemy_skills.csv` + `enemy_skill_effects.csv` | 技能 + 效果 |
| 玩家技能 | `skills/skills.csv` + `skill_effects.csv` | `slot` = 技能天然槽位；`skill_effects` 支持 `parent`+`slot` 嵌套控制流 |
| 状态 | `statuses/statuses.csv` + `status_triggers.csv` + `status_trigger_effects.csv` + `status_apply_effects.csv` + `status_remove_effects.csv` | 状态 + 触发器 + 效果 |
| 战斗 | `battles/battles.csv` | 一场战斗一行（敌人/奖励/布局） |
| 卡牌 | `cards/cards.csv` + `card_special.csv` + `card_special_effects.csv` | 普通牌 A~10 + JQK/Joker + `rarity`；特殊行为 hold/trigger/active |
| 剧本 | `campaigns/campaigns.csv` + `campaign_stages.csv` | 剧本 + 关卡顺序 |
| 角色 | `characters/characters.csv` + `character_skills.csv` | 初始属性 + `starting_deck` + 技能槽位 |
| 商店 | `shops/shops.csv` | 随机货架/稀有度权重/价格/刷新/删卡 |
| 天气/场地 | `environments/environments.csv` + 触发器子表 | 1 天气 + 1 场地，默认宁静/虚空 |
| 百科 | `encyclopedia/encyclopedia.csv` | 帮助「百科」页的概念条目（状态/词条/卡牌状态自动生成） |
| 塔罗关卡 | `tarot/<关卡>/cards.csv` + `card_effect.csv` + `deck.csv` + `deck_constraints.csv` + `deck_effect.csv` | 一幕一套 |
| 共享隐藏牌 | `tarot/hidden/cards.csv` + `card_effect.csv` | 各关之外，可重复使用 |
| 探索节点 | `tarot/<关卡>/<type>_nodes.csv` | 分 narrative/choice/battle/shop/settlement/card_check；嵌套效果/选项用 JSON |

## 三、写法

- **主键**（`id`/`battle_id`/`card_id`…）= 文件名；不能重复、不能空。
- **引用**填 id，不填路径；列表用竖线：`claw\|bite`。
- **路径**填完整 `res://...`；**JSON** 用双引号、不能换行、无尾逗号。
- 布尔 `TRUE`/`FALSE`；留空 = 默认值。
- 枚举写英文名（可带空格）：`Pair`、`Single Enemy`、`Common`、`Spade`、`Passive Hold`、`Auto`。

| 列 | 可填 |
|---|---|
| `pattern_type` | `Invalid` `Single` `Pair` `Three Of A Kind` `Straight` `Flush` `Full House` `Four Of A Kind` |
| `target_type` | `None` `Self` `Player` `Single Enemy` `All Enemies` |
| `rarity` | `Common` `Uncommon` `Rare` `Legendary` |
| `suit` | `Spade` `Heart` `Club` `Diamond` |
| `card_type` | `Normal` `Passive Hold` `Passive Trigger` `Active` `Big Joker` `Small Joker` |
| `stack_behavior` | `Refresh` `Stack` |
| `stack_aggregation` | `Sum` `Max` `Unique` |
| `disposition` | `Positive` `Negative` `Neutral` |
| `trigger_type` | `Periodic` `Reactive` `Manual` |
| `battle_type` | `Normal` `Elite` `Boss` `Event` |
| `damage_type` | 空/`physical`=`slash`；`slash` `pierce` `blunt` `burn` `freeze` `poison` `force` `psychic` `radiant` `necrotic` |
| `damage_interaction` | `None` `Weakness` `Resistance` `Immunity`（状态用） |
| 技能 `slot` | `PAIR` `STRAIGHT` `FLUSH` `THREE_OF_A_KIND` `FULL_HOUSE` `FOUR_OF_A_KIND` `SPADE` `HEART` `CLUB` `DIAMOND` |
| 卡牌 `rarity` / 技能 `rarity` | `Common` `Uncommon` `Rare` `Legendary` |
| 塔罗 `card_type` | `Node` `Effect` |

## 四、效果别名（`effect` 列）

`damage` `dot` `player_damage` `heal` `block` `strip_block` `reduce_block` `draw` `buff_draw` `apply_status` `cleanse` `corruption` `cycle` `scry` `discard` `discard_cards` `discard_from_draw` `destroy_from_discard` `destroy_selected` `execute` `sequence` `conditional` `repeat_until` `enemy_discard` `enemy_draw` `replay_last_skill` `damage_lowest_enemy_chain` `set_var` `passive_bonus` `transform_card` `set_environment`

`reduce_block`：减少目标护甲；填 `amount` 为固定值，留空/0 清空当前护甲；无护甲时跳过。

`cleanse`：`target_scope=self` 净化玩家自己；`target_scope=targets` 净化当前技能目标（敌方自我净化用）。

怪物没有手牌：对怪物弃牌统一从威势（planned might）中弃，使用 `enemy_discard`，或 `discard` + `target_scope=targets`。

通用列：`amount`（数值）、`stacks`（层数/弱点数值）、`damage_type`、`status`（状态 id）、`extra_params`（JSON 兜底）。

伤害结算：基础 + 力量 + 弱点 − 抗力 − 固定减伤 → 免疫则 0 → ×易伤 ×环境。
DoT 不吃力量/易伤/固定减伤，但仍吃弱点/抗力/免疫。
弱点/抗力/免疫只有 3 个通用状态：`weakness` / `resistance` / `immunity`。
`apply_status` 用 `damage_type` 列绑定类型（如 `burn`），层数=数值，`duration` 控制持续时间（-1=常驻）。
通用叠加：`Sum` 求和 / `Max` 取最高（弱点、抗力）/ `Unique` 只判断存在（免疫）。
当前荆棘、嗜血护符对通用伤害触发。

## 五、控制流（`parent` + `slot`）

| 效果 | `slot` 分支 |
|---|---|
| `conditional` | `if_true` / `if_false` |
| `sequence` | `seq` |
| `repeat_until` | `body`（while：先判断后执行） |

```csv
skill_id,order,parent,slot,effect,amount,extra_params
culling_blade,1,,,conditional,,"{""condition"":""target_hp <= 10""}"
culling_blade,2,1,if_true,execute,,
culling_blade,3,1,if_false,damage,5,
```

> 同一 `parent`+`slot` 写多行 = 按 `order` 顺序执行（不需要 sequence）。
> 循环体用 `slot=body`，参数写 `stop_condition` / `max_repeats`；`repeat_count` 每个循环独立。

条件变量（推荐用 `info.xxx`）：
`target_hp` `target_max_hp` `target_block` `target_dead` `caster_hp` `caster_max_hp` `caster_block` `caster_dead` `enemy_count` `same_type_enemy_count` `lowest_enemy_hp` `highest_enemy_hp` `hand_size` `draw_pile_size` `discard_pile_size` `deck_total` `gold` `turn_number` `repeat_count` `cards_played_this_turn` `skills_used_this_turn` `cards_drawn_this_turn` `cards_discarded_this_turn` `damage_dealt_this_turn` `damage_taken_this_turn` `heal_this_turn` `block_gained_this_turn` `target_<状态id>` `caster_<状态id>`

旧变量仍可用：`target_hp` `target_block` `target_dead` `caster_hp` `caster_dead` `repeat_count`。

维度查询 `q.xxx(...)`：`played_suit("spade")` `played_rank(13)` `played_card("id")` `discarded_suit("heart")` `discarded_card("id")` `discarded_reason("discard_phase")` `damage_dealt_of_type("poison")` `damage_taken_of_type("slash")` `damage_dealt_by("PlayerController")` `damage_taken_from("Enemy_0")` `skill_used("PAIR")` `skill_named("元素调和")`

## 六、角色技能槽位

`character_skills.csv`：`character_id, order, slot, skill`。槽位 = 牌型名（`PAIR`/`STRAIGHT`/`FLUSH`/`THREE_OF_A_KIND`/`FULL_HOUSE`/`FOUR_OF_A_KIND`）或花色名（`SPADE`/`HEART`/`CLUB`/`DIAMOND`）。**一个槽位只能挂一个技能**，技能可跨角色复用。

`characters.csv` 里 `discard_retain`：弃牌阶段有效上限 = `base_max_hand_size + discard_retain`。
`starting_deck`：列出该角色开局的全部卡牌 id（竖线分隔），不再自动生成或追加特殊牌。

## 七、变牌

`transform_card`：`source`(`hand`/`draw`/`discard`/`any`/`played`/`enemy`/`all_enemies`) + `pick`(`choose`/`random`/`top`/`all`) + `mode`(`set_rank`/`set_suit`/`rank_delta`/`become`/`copy_rank`) + `duration`(`until_discard`/`end_of_battle`/`until_rest`/`permanent`)。
`copy_rank` 用 `ref: hand_first_excluding_played`；`source=hand` / `any` 会排除本次打出的牌。
改点数/花色保留特殊能力；`become` 才替换能力；大小王不能被变。

## 八、商店

`shops.csv` 每行一个商店：`card_offer_count` / `skill_offer_count` / `card_rarity_weights` / `skill_rarity_weights` / `sale_chance` / `reroll_*` / `remove_*`。
技能购买只会顶替 `skills.csv` 里 `slot` 对应的槽位，不能移动槽位；每个商店只能删 1 张牌。

## 九、天气 / 场地

同时 1 个天气 + 1 个场地；默认 `serenity`（宁静）/ `void`（虚空）。其他环境自然结束后回到默认，被替换时不回默认。
计时：战斗完整一轮 -1；每翻 1 张塔罗牌 -1；默认环境不 tick。
`set_environment` 参数：`environment_id`、`duration`、`mode`（`replace`/`refresh`/`extend`）。

## 十、报错对照

| 报错 | 处理 |
|---|---|
| 主键重复 | 删重复行 |
| 引用找不到 | 检查 id 拼写 / 目标 `.tres` 是否存在 |
| 枚举值非法 | 按上表英文名填 |
| JSON 解析失败 | 双引号、去掉尾逗号、别换行 |
| 改 A 表却提示 B 表全变 | `.tres` 与 CSV 不同步 → 先 `export all` 再改 |
| 导入后游戏没变 | 忘了生成注册表 |
| 中文乱码 | CSV 存成 UTF-8 |

**新增内容后必须重新生成注册表**，否则按 id 查不到新资源。
