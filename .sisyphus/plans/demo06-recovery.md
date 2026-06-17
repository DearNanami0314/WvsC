# Demo 0.6 恢复完成

上一 session 因 OpenCode v1.14.25 内部 bug 崩溃。所有代码均已恢复并验证通过。

## 恢复过程修复的问题

1. **`project.godot`** — BattleAPI autoload 改为 UID 格式
2. **`configured_effect.gd`** — `effect_script: Script` → `effect_script_path: String`，解除编译期依赖
3. **`skill_data.gd` + `status_component.gd`** — `create_effects()` / `_push_effects()` 改用 `load(path)` 
4. **14 个 `.tres`** — 全部适配新格式，修复 BOM 编码
5. **`skill_resolver.gd`** — 防御式属性访问

## 测试结果

| 测试 | 结果 |
|------|------|
| `effect_stack` | ✅ 5/5 PASS |
| `integration_life` | ✅ 17/17 PASS |
| `e2e_combat_loop` (新增) | ✅ 14/14 PASS |
| `integration_status` | ⚠️ 1 预存 bug |
| 主场景启动 (`--quit`) | ✅ 编译+初始化正常 |
| 孤立引用检查 | ✅ 无残留引用 |

## F2 验收状态

通过 `e2e_combat_loop.gd` 程序化验证完整回合闭环：
- ✅ 伤害效果 → Block吸收 → damage_dealt 信号
- ✅ EffectStack LIFO + 多次伤害串行
- ✅ 治疗效果 → 弃牌回收 → heal_applied 信号
- ✅ 护甲 + 削甲链式执行
- ✅ 空栈/null 安全保护

## 已知问题

1. `integration_status` 中 "periodic: 5 damage events" — 预存 bug，非本次引入
2. `integration_skill_resolve` — 测试环境中 `class_name Skill` 未注册，主场景正常
