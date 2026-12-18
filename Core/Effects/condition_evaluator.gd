class_name ConditionEvaluator
extends RefCounted

# =========================================================
# 条件表达式求值器 (Demo 1.6 / 1.7 info 快照)
# 职责：用 Godot 内置 Expression 求值战斗内条件表达式
# 作用域（表达式中可直接使用的标识符，parse 时全量登记）：
#   caster(Node)        —— 施法者节点（context.source_node）
#   target(Node)        —— 首个目标节点（context.targets[0]）
#   context(Dictionary) —— 完整运行时上下文
#   info(Dictionary)    —— 战场事实快照（BattleQuery.snapshot）
#   q(BattleInfoQuery)  —— 回合内维度查询（q.played_suit / q.damage_taken_of_type ...）
#   target_hp / target_dead / target_block
#   caster_hp / caster_dead / repeat_count（旧变量，保持兼容）
# 示例：
#   'target_dead'
#   'target_hp < 10'
#   'repeat_count >= 3'
#   'info.enemy_count >= 2'
#   'info.target_poison >= 3 and info.hand_size >= 1'
#   'q.played_suit("spade") >= 3'
#   'q.damage_taken_this_turn == 0'（错误示例：应为 info.damage_taken_this_turn）
# 返回：{ ok: bool, value: bool, error: String }
# 说明：info 仅在表达式文本包含 "info" 时构建，q 仅在包含 "q." 时构建
# =========================================================

## 表达式作用域（parse 时登记，顺序 = 输入数组顺序）
const INPUT_NAMES: Array[String] = [
	"caster", "target", "context", "info", "q", "vars",
	"target_hp", "target_dead", "target_block",
	"caster_hp", "caster_dead", "repeat_count", "status_stacks",
]


# =========================================================
# 公开接口
# =========================================================

static func evaluate(text: String, context: Dictionary) -> Dictionary:
	var r := evaluate_value(text, context)
	if not bool(r.get("ok", false)):
		return {"ok": false, "value": false, "error": str(r.get("error", ""))}
	return {"ok": true, "value": bool(r.get("value", false))}


## 求值并返回原始值（数值/布尔），供效果参数动态取值（amount_expr / stacks_expr）
static var _expr_cache: Dictionary = {}
static var _regex_cache: Dictionary = {}


static func _get_regex(pattern: String) -> RegEx:
	if _regex_cache.has(pattern):
		return _regex_cache[pattern]
	var re := RegEx.new()
	re.compile(pattern)
	_regex_cache[pattern] = re
	return re


static func _get_parsed_expr(t: String) -> Dictionary:
	if _expr_cache.has(t):
		return _expr_cache[t]
	var expr := Expression.new()
	var err := expr.parse(t, PackedStringArray(INPUT_NAMES))
	var entry := {
		"ok": err == OK,
		"expr": expr,
		"error": expr.get_error_text() if err != OK else "",
	}
	if _expr_cache.size() >= 512:
		_expr_cache.clear()
	_expr_cache[t] = entry
	return entry


static func evaluate_value(text: String, context: Dictionary) -> Dictionary:
	var t := text.strip_edges()
	if t.is_empty():
		return {"ok": false, "value": null, "error": "表达式为空"}

	var names := PackedStringArray(INPUT_NAMES)
	var parsed := _get_parsed_expr(t)
	if not bool(parsed.ok):
		return {"ok": false, "value": null, "error": str(parsed.error)}
	var expr: Expression = parsed.expr
	var inputs := _build_inputs(context, names, t)
	var value = expr.execute(inputs, null, false)
	if expr.has_execute_failed():
		return {"ok": false, "value": null, "error": expr.get_error_text()}

	return {"ok": true, "value": value}


## 仅校验：语法 + info 字段名白名单（不执行，不需要运行时 context）
## 供 CSV 导入期使用，避免条件写错后在运行时静默走 false
static func validate(text: String) -> Dictionary:
	var t := text.strip_edges()
	if t.is_empty():
		return {"ok": true, "error": ""}

	var parsed := _get_parsed_expr(t)
	if not bool(parsed.ok):
		return {"ok": false, "error": str(parsed.error)}

	# Expression.parse 不校验未知标识符（targethp 也能通过），这里补白名单
	var unknown := _unknown_identifiers(t)
	if not unknown.is_empty():
		return {"ok": false, "error": "未知变量: %s" % ", ".join(unknown)}

	var re := _get_regex("\\binfo\\.([A-Za-z_][A-Za-z0-9_]*)")
	for m in re.search_all(t):
		var key := m.get_string(1)
		if not BattleQuery.is_valid_fact(key):
			return {"ok": false, "error": "未知的 info 字段 '%s'（见策划指南 §6.3）" % key}

	# q.<方法>("字面量参数") 校验
	var re_q := _get_regex("\\bq\\.([A-Za-z_][A-Za-z0-9_]*)\\s*\\(\\s*\"([^\"]*)\"\\s*\\)")
	for m in re_q.search_all(t):
		var qerr := BattleInfoQuery.validate_call(m.get_string(1), m.get_string(2))
		if not qerr.is_empty():
			return {"ok": false, "error": qerr}

	# 方法名白名单（覆盖数字参数/无参数调用）
	var re_qm := _get_regex("\\bq\\.([A-Za-z_][A-Za-z0-9_]*)")
	for m in re_qm.search_all(t):
		var meth := m.get_string(1)
		if not BattleInfoQuery.PUBLIC_METHODS.has(meth):
			return {"ok": false, "error": "未知的查询方法 '%s'" % meth}

	return {"ok": true, "error": ""}


## 提取未被登记的裸标识符（忽略字符串、成员访问、关键字与函数名）
static func _unknown_identifiers(t: String) -> Array[String]:
	var src := t
	src = _get_regex("\"[^\"]*\"|'[^']*'").sub(src, "", true)
	src = _get_regex("\\.[A-Za-z_][A-Za-z0-9_]*").sub(src, "", true)

	var allowed := {
		"true": true, "false": true, "null": true,
		"and": true, "or": true, "not": true, "in": true,
		"PI": true, "TAU": true, "INF": true, "NAN": true,
	}
	var out: Array[String] = []
	for m in _get_regex("\\b[A-Za-z_][A-Za-z0-9_]*\\b").search_all(src):
		var id := m.get_string()
		if allowed.has(id) or INPUT_NAMES.has(id):
			continue
		# 函数调用（max(...) 等）交给 Expression 自己判定
		if src.substr(m.get_end(), 1) == "(":
			continue
		out.append(id)
	return out


# =========================================================
# 内部实现
# =========================================================

## 按 names 顺序构建输入值数组（顺序必须与 parse 的 input_names 完全一致）
static func _build_inputs(context: Dictionary, names: PackedStringArray, text: String) -> Array:
	var targets = context.get("targets", [])
	var target = targets[0] if (targets is Array and not targets.is_empty()) else null
	var caster = context.get("source_node")

	var table := {
		"caster": caster,
		"target": target,
		"context": context,
		# 只有表达式真的用到 info 才构建快照
		"info": BattleQuery.snapshot(context) if text.contains("info") else {},
		# 只有用到 q. 才构建查询对象（带上当前目标名，供"上回合"类查询使用）
		"q": _build_query(context, text) if text.contains("q.") else null,
		# 共享变量袋（set_var 写入；浅拷贝保留引用）
		"vars": context.get("vars", {}),
		"target_hp": BattleQuery.hp(target),
		"target_dead": BattleQuery.is_dead(target),
		"target_block": BattleQuery.block(target),
		"caster_hp": BattleQuery.hp(caster),
		"caster_dead": BattleQuery.is_dead(caster),
		"repeat_count": int(context.get("repeat_count", 0)),
		"status_stacks": int(context.get("status_stacks", 0)),
	}

	var inputs: Array = []
	for name in names:
		inputs.append(table.get(name, null))
	return inputs


static func _build_query(context: Dictionary, _text: String) -> BattleInfoQuery:
	var t = BattleQuery.main_target(context)
	var target_name := ""
	if t is Node:
		target_name = str((t as Node).name)
	return BattleInfoQuery.new(BattleQuery.battle_log_of(context), target_name, context)
