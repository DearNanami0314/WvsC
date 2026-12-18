class_name NodeCsv
extends RefCounted

# =========================================================
# 探索节点 CSV 编解码 (Demo 1.9-P6)
#
# 设计目标：
#   - 每一个 stage 的每一种节点一张表，字段取并集
#   - 嵌套结构（StatEffect / ConfiguredEffect / ConditionData / ExploreOption）
#     用 JSON 单元格保存，避免为每个子结构再拆一张表
#   - 导出：Data/Tarot/<stage>/nodes/**/*.tres → Design/Tables/tarot/<stage>/<type>_nodes.csv
#   - 导入：CSV → Data/Tarot/<stage>/nodes/<type>/<id>.tres
#
# 说明：
#   - 旧节点的 .tres 保留不删，索引只指向 nodes/<type>/ 下的新文件
#   - 每个类型目录独立清理 orphan，不会误删其它类型
# =========================================================

const ROOT := "res://Data/Tarot/"
const TABLES := "res://Design/Tables/tarot/"
const TYPES: Array[String] = [
	"narrative", "choice", "battle", "shop", "settlement", "card_check",
]
const TYPE_SCRIPT := {
	"narrative": "res://CustomResources/narrative_node.gd",
	"choice": "res://CustomResources/choice_node.gd",
	"battle": "res://CustomResources/battle_node.gd",
	"shop": "res://CustomResources/shop_node.gd",
	"settlement": "res://CustomResources/settlement_node.gd",
	"card_check": "res://CustomResources/card_check_node.gd",
}
const TYPE_CN := {
	"narrative": "叙事",
	"choice": "选择",
	"battle": "战斗",
	"shop": "商店",
	"settlement": "结算",
	"card_check": "抽卡判定",
}


# =========================================================
# 导出
# =========================================================

static func export_all() -> Dictionary:
	var report := {"ok": false, "files": 0, "nodes": 0, "errors": []}
	var paths := _scan_node_files(ROOT)
	if paths.is_empty():
		report.errors.append("没有找到节点 .tres")
		return report

	# stage -> type -> id -> path（同 id 优先 typed 目录，避免旧/新重复）
	var grouped := {}
	for path in paths:
		var stage := _stage_of(path)
		if stage.is_empty():
			continue
		var res: Resource = load(path)
		if res == null:
			report.errors.append("无法加载: %s" % path)
			continue
		var type := _type_of(res)
		if type.is_empty():
			continue
		if not grouped.has(stage):
			grouped[stage] = {}
		if not grouped[stage].has(type):
			grouped[stage][type] = {}
		var node_id := str(res.get("id")).strip_edges()
		if node_id.is_empty():
			report.errors.append("节点缺 id: %s" % path)
			continue
		if grouped[stage][type].has(node_id) and not _is_typed_path(path, type):
			continue
		grouped[stage][type][node_id] = path

	for stage in grouped.keys():
		for type in grouped[stage].keys():
			report.nodes += grouped[stage][type].size()

	var stages := grouped.keys()
	stages.sort()
	for stage in stages:
		var by_type: Dictionary = grouped[stage]
		for type in TYPES:
			if not by_type.has(type):
				continue
			var ids: Array = by_type[type].keys()
			ids.sort()
			var rows: Array = [_columns(type)]
			for node_id in ids:
				var node: Resource = load(str(by_type[type][node_id]))
				if node == null:
					report.errors.append("无法加载: %s" % str(by_type[type][node_id]))
					continue
				rows.append(_node_to_row(node, type, stage))
			var csv_path := _csv_path(stage, type)
			if CsvIO.write_file(csv_path, rows):
				report.files += 1
			else:
				report.errors.append("写入失败: %s" % csv_path)

	report.ok = report.errors.is_empty()
	return report


static func _columns(type: String) -> Array:
	var cols: Array = [
		"id", "stage", "display_name", "description", "next_node_id",
		"background", "on_enter_effect", "on_exit_effect",
		"on_complete_effects",
		"branch1_flag", "branch1_op", "branch1_value", "branch1_target",
		"branch2_flag", "branch2_op", "branch2_value", "branch2_target",
		"branch3_flag", "branch3_op", "branch3_value", "branch3_target",
		"branch4_flag", "branch4_op", "branch4_value", "branch4_target",
	]
	match type:
		"narrative":
			cols.append_array(["narrative_text", "speaker", "illustration"])
		"choice":
			cols.append_array(["event_text", "illustration", "options"])
		"battle":
			cols.append_array([
				"battle_config", "victory_next_node", "defeat_next_node",
				"rewards_gold", "rewards_cards", "rewards_random_card_pool",
			])
		"shop":
			cols.append_array(["shop_data"])
		"settlement":
			cols.append_array([
				"stats_to_show", "settlement_title", "settlement_subtitle", "unlock_hint",
			])
		"card_check":
			cols.append_array([
				"title", "prompt", "draw_count", "subject", "comparator",
				"target_value", "target_suit", "target_color", "aggregate",
				"required_count", "value_bonus_modifier", "count_bonus_modifier",
				"success_next_node", "fail_next_node",
				"on_success_effect", "on_fail_effect",
			])
	return cols


static func _node_to_row(node: Resource, type: String, stage: String) -> Array:
	var cols := _columns(type)
	var row: Array = []
	for col in cols:
		row.append(stage if col == "stage" else _encode(node, type, str(col)))

	# 旧 next/victory/defeat/success/fail 字段 → branch1/2（保留旧字段兼容）
	var b1 := str(node.get("branch1_target"))
	var b2 := str(node.get("branch2_target"))
	match type:
		"battle":
			if b1.is_empty():
				b1 = str(node.get("victory_next_node"))
			if b2.is_empty():
				b2 = str(node.get("defeat_next_node"))
		"card_check":
			if b1.is_empty():
				b1 = str(node.get("success_next_node"))
			if b2.is_empty():
				b2 = str(node.get("fail_next_node"))
		"narrative", "shop", "settlement":
			if b1.is_empty():
				b1 = str(node.get("next_node_id"))
	if not b1.is_empty():
		row[cols.find("branch1_target")] = b1
	if not b2.is_empty():
		row[cols.find("branch2_target")] = b2
	return row


static func _encode(node: Resource, _type: String, col: String) -> String:
	match col:
		"background":
			return _path_of(node.get("background"))
		"illustration":
			return _path_of(node.get("illustration"))
		"on_enter_effect":
			return _json_or_empty(_stat_to_dict(node.get("on_enter_effect")))
		"on_exit_effect":
			return _json_or_empty(_stat_to_dict(node.get("on_exit_effect")))
		"on_success_effect":
			return _json_or_empty(_stat_to_dict(node.get("on_success_effect")))
		"on_fail_effect":
			return _json_or_empty(_stat_to_dict(node.get("on_fail_effect")))
		"on_complete_effects":
			return _json_or_empty(_effects_to_array(node.get("on_complete_effects")))
		"options":
			return _json_or_empty(_options_to_array(node.get("options")))
		"battle_config":
			return _path_of(node.get("battle_config"))
		"shop_data":
			return _path_of(node.get("shop_data"))
		"rewards_cards":
			return _json_array_paths(node.get("rewards_cards"))
		"rewards_random_card_pool":
			return _json_array_paths(node.get("rewards_random_card_pool"))
		"stats_to_show":
			return _json_array(node.get("stats_to_show"))
		_:
			var v = node.get(col)
			if v == null:
				return ""
			if typeof(v) == TYPE_BOOL:
				return "true" if v else "false"
			return str(v)


# =========================================================
# 导入
# =========================================================

static func import_all(apply: bool = false) -> Dictionary:
	var report := {"ok": false, "nodes": 0, "written": 0, "orphans": 0, "errors": []}
	var stages := _list_stages()
	if stages.is_empty():
		report.errors.append("没有找到 stage 目录")
		return report

	var entries: Array = []
	var tables: Array = []
	for stage in stages:
		for type in TYPES:
			var csv_path := _csv_path(stage, type)
			var raw := CsvIO.read_file(csv_path)
			if raw.is_empty():
				continue
			var table := CsvIO.to_dicts(raw)
			if table.headers.is_empty():
				report.errors.append("空表: %s" % csv_path)
				continue
			if not table.headers.has("id"):
				report.errors.append("缺 id 列: %s" % csv_path)
				continue
			var ids := {}
			for i in range(table.rows.size()):
				var row: Dictionary = table.rows[i]
				var node_id := str(row.get("id", "")).strip_edges()
				if node_id.is_empty():
					report.errors.append("%s:%d id 为空" % [csv_path, i + 2])
					continue
				if ids.has(node_id):
					report.errors.append("%s:%d id 重复: %s" % [csv_path, i + 2, node_id])
					continue
				ids[node_id] = true
				var node := _row_to_node(row, type, report)
				if node == null:
					continue
				report.nodes += 1
				entries.append({
					"node": node,
					"type": type,
					"path": _node_path(stage, type, node_id),
					"source": "%s:%d" % [csv_path, i + 2],
				})
			tables.append({"stage": stage, "type": type, "ids": ids})

	_validate_graph(entries, report)
	if apply and report.errors.is_empty():
		for e in entries:
			var target := str(e.path)
			var dir := target.get_base_dir()
			if not DirAccess.dir_exists_absolute(dir):
				DirAccess.make_dir_recursive_absolute(dir)
			var err := ResourceSaver.save(e.node, target)
			if err != OK:
				report.errors.append("写入失败 %s (err=%d)" % [target, err])
			else:
				report.written += 1
		if report.errors.is_empty():
			for t in tables:
				report.orphans += _clean_orphans(str(t.stage), str(t.type), t.ids)

	report.ok = report.errors.is_empty()
	return report


## 校验全局节点图：id 唯一、目标存在、无自环与环。
static func _validate_graph(entries: Array, report: Dictionary) -> void:
	var by_id := {}
	for e in entries:
		var node_id := str(e.node.get("id"))
		if by_id.has(node_id):
			report.errors.append("%s 全局 id 重复: %s" % [e.source, node_id])
		else:
			by_id[node_id] = e

	var edges := {}
	for e in entries:
		var node_id := str(e.node.get("id"))
		var targets := _node_targets(e.node, str(e.type))
		edges[node_id] = targets
		for t in targets:
			if t == node_id:
				report.errors.append("%s 节点自环: %s" % [e.source, node_id])
			elif not t.begins_with("$") and not by_id.has(t):
				report.errors.append("%s 目标不存在: %s -> %s" % [e.source, node_id, t])

	var adj := {}
	for node_id in edges.keys():
		var next_list: Array[String] = []
		for t in edges[node_id]:
			if t != node_id and by_id.has(t):
				next_list.append(t)
		adj[node_id] = next_list

	var state := {}
	for node_id in adj.keys():
		if int(state.get(node_id, 0)) == 0:
			if _dfs_cycle(str(node_id), adj, state, [], report):
				break


static func _node_targets(node: Resource, type: String) -> Array[String]:
	var out: Array[String] = []
	_push_target(out, str(node.get("next_node_id")))
	for i in range(1, 5):
		_push_target(out, str(node.get("branch%d_target" % i)))
	if type == "battle":
		_push_target(out, str(node.get("victory_next_node")))
		_push_target(out, str(node.get("defeat_next_node")))
	elif type == "card_check":
		_push_target(out, str(node.get("success_next_node")))
		_push_target(out, str(node.get("fail_next_node")))
	elif type == "choice":
		var options = node.get("options")
		if options != null:
			for o in options:
				if o != null:
					_push_target(out, str(o.next_node_id))
	return out


static func _push_target(out: Array[String], raw: String) -> void:
	var t := raw.strip_edges()
	if not t.is_empty() and not out.has(t):
		out.append(t)


static func _dfs_cycle(node_id: String, adj: Dictionary, state: Dictionary, stack: Array, report: Dictionary) -> bool:
	state[node_id] = 1
	stack.append(node_id)
	for next_id in adj.get(node_id, []):
		var color := int(state.get(next_id, 0))
		if color == 1:
			var idx := stack.find(next_id)
			var path: Array = stack.slice(idx)
			path.append(next_id)
			report.errors.append("节点环: %s" % " -> ".join(path))
			return true
		if color == 0 and _dfs_cycle(str(next_id), adj, state, stack, report):
			return true
	state[node_id] = 2
	stack.pop_back()
	return false


static func _row_to_node(row: Dictionary, type: String, report: Dictionary) -> Resource:
	var script_path := str(TYPE_SCRIPT.get(type, ""))
	if script_path.is_empty():
		report.errors.append("未知类型: %s" % type)
		return null
	var script: Script = load(script_path)
	if script == null:
		report.errors.append("无法加载脚本: %s" % script_path)
		return null
	var node: Resource = script.new()

	node.set("id", str(row.get("id", "")).strip_edges())
	node.set("display_name", str(row.get("display_name", "")))
	node.set("description", str(row.get("description", "")))
	node.set("next_node_id", str(row.get("next_node_id", "")))
	node.set("background", _load_path(str(row.get("background", ""))))
	node.set("on_enter_effect", _stat_from_cell(row.get("on_enter_effect")))
	node.set("on_exit_effect", _stat_from_cell(row.get("on_exit_effect")))
	node.set("on_complete_effects", _effects_from_cell(row.get("on_complete_effects")))

	for i in range(1, 5):
		var p := "branch%d_" % i
		node.set(p + "flag", str(row.get(p + "flag", "")))
		node.set(p + "op", _op_or_default(str(row.get(p + "op", ""))))
		node.set(p + "value", _int_cell(row.get(p + "value")))
		node.set(p + "target", str(row.get(p + "target", "")))

	match type:
		"narrative":
			node.set("narrative_text", str(row.get("narrative_text", "")))
			node.set("speaker", str(row.get("speaker", "")))
			node.set("illustration", _load_path(str(row.get("illustration", ""))))
		"choice":
			node.set("event_text", str(row.get("event_text", "")))
			node.set("illustration", _load_path(str(row.get("illustration", ""))))
			node.set("options", _options_from_cell(row.get("options")))
		"battle":
			node.set("battle_config", _load_path(str(row.get("battle_config", ""))))
			node.set("victory_next_node", str(row.get("victory_next_node", "")))
			node.set("defeat_next_node", str(row.get("defeat_next_node", "")))
			node.set("rewards_gold", _int_cell(row.get("rewards_gold")))
			node.set("rewards_cards", _load_cards(row.get("rewards_cards")))
			node.set("rewards_random_card_pool", _load_cards(row.get("rewards_random_card_pool")))
		"shop":
			node.set("shop_data", _load_path(str(row.get("shop_data", ""))))
		"settlement":
			node.set("stats_to_show", _array_to_packed(row.get("stats_to_show")))
			node.set("settlement_title", str(row.get("settlement_title", "")))
			node.set("settlement_subtitle", str(row.get("settlement_subtitle", "")))
			node.set("unlock_hint", str(row.get("unlock_hint", "")))
		"card_check":
			node.set("title", str(row.get("title", "")))
			node.set("prompt", str(row.get("prompt", "")))
			node.set("draw_count", _int_cell(row.get("draw_count")))
			node.set("subject", _int_cell(row.get("subject")))
			node.set("comparator", _int_cell(row.get("comparator")))
			node.set("target_value", _int_cell(row.get("target_value")))
			node.set("target_suit", str(row.get("target_suit", "")))
			node.set("target_color", str(row.get("target_color", "")))
			node.set("aggregate", _int_cell(row.get("aggregate")))
			node.set("required_count", _int_cell(row.get("required_count")))
			node.set("value_bonus_modifier", str(row.get("value_bonus_modifier", "")))
			node.set("count_bonus_modifier", str(row.get("count_bonus_modifier", "")))
			node.set("success_next_node", str(row.get("success_next_node", "")))
			node.set("fail_next_node", str(row.get("fail_next_node", "")))
			node.set("on_success_effect", _stat_from_cell(row.get("on_success_effect")))
			node.set("on_fail_effect", _stat_from_cell(row.get("on_fail_effect")))

	return node


# =========================================================
# 子结构 JSON
# =========================================================

static func _stat_to_dict(e) -> Dictionary:
	if e == null:
		return {}
	return {
		"gold_change": int(e.gold_change),
		"heal_amount": int(e.heal_amount),
		"damage_amount": int(e.damage_amount),
		"add_cards": _paths_of(e.add_cards),
		"discard_from_draw": int(e.discard_from_draw),
		"destroy_random_cards": int(e.destroy_random_cards),
		"set_flags": _array_of(e.set_flags),
		"set_flag_values": e.set_flag_values.duplicate(true),
		"add_modifiers": e.add_modifiers.duplicate(true),
		"add_pre_battle_statuses": e.add_pre_battle_statuses.duplicate(true),
		"is_rest": bool(e.is_rest),
		"set_weather": _path_of(e.set_weather),
		"set_field": _path_of(e.set_field),
		"environment_duration": int(e.environment_duration),
		"environment_mode": str(e.environment_mode),
	}


static func _stat_from_cell(cell) -> StatEffect:
	var d := _parse_json_obj(cell)
	if d.is_empty():
		return null
	var e := StatEffect.new()
	e.gold_change = int(d.get("gold_change", 0))
	e.heal_amount = int(d.get("heal_amount", 0))
	e.damage_amount = int(d.get("damage_amount", 0))
	e.add_cards = _load_cards(d.get("add_cards"))
	e.discard_from_draw = int(d.get("discard_from_draw", 0))
	e.destroy_random_cards = int(d.get("destroy_random_cards", 0))
	e.set_flags = _array_to_packed(d.get("set_flags"))
	e.set_flag_values = _int_dict(d.get("set_flag_values"))
	e.add_modifiers = _float_dict(d.get("add_modifiers"))
	e.add_pre_battle_statuses = _int_dict(d.get("add_pre_battle_statuses"))
	e.is_rest = bool(d.get("is_rest", false))
	e.set_weather = _load_path(str(d.get("set_weather", "")))
	e.set_field = _load_path(str(d.get("set_field", "")))
	e.environment_duration = int(d.get("environment_duration", -2))
	e.environment_mode = str(d.get("environment_mode", "replace"))
	return e


static func _effects_to_array(effects) -> Array:
	var out: Array = []
	if effects == null:
		return out
	for e in effects:
		if e == null:
			continue
		out.append({
			"script": str(e.effect_script_path),
			"params": e.params.duplicate(true),
		})
	return out


static func _effects_from_cell(cell) -> Array[ConfiguredEffect]:
	var out: Array[ConfiguredEffect] = []
	var arr = _parse_json_arr(cell)
	for d in arr:
		if typeof(d) != TYPE_DICTIONARY:
			continue
		var e := ConfiguredEffect.new()
		e.effect_script_path = str(d.get("script", ""))
		var params = d.get("params", {})
		e.params = params.duplicate(true) if typeof(params) == TYPE_DICTIONARY else {}
		out.append(e)
	return out


static func _conditions_to_dict(c: ConditionData) -> Dictionary:
	if c == null:
		return {}
	return {
		"target": c.target,
		"comparison": int(c.comparison),
		"expected_value": int(c.expected_value),
	}


static func _condition_from_dict(d) -> ConditionData:
	if typeof(d) != TYPE_DICTIONARY or d.is_empty():
		return null
	var c := ConditionData.new()
	c.target = str(d.get("target", ""))
	c.comparison = int(d.get("comparison", ConditionData.Comparison.HAS_FLAG))
	c.expected_value = int(d.get("expected_value", 0))
	return c


static func _options_to_array(options) -> Array:
	var out: Array = []
	if options == null:
		return out
	for o in options:
		if o == null:
			continue
		out.append({
			"label": str(o.label),
			"description": str(o.description),
			"condition": _conditions_to_dict(o.condition),
			"hides_if_unmet": bool(o.hides_if_unmet),
			"effect": _stat_to_dict(o.effect),
			"on_select_effects": _effects_to_array(o.on_select_effects),
			"next_node_id": str(o.next_node_id),
			"branch_index": int(o.branch_index),
		})
	return out


static func _options_from_cell(cell) -> Array[ExploreOption]:
	var out: Array[ExploreOption] = []
	var arr = _parse_json_arr(cell)
	for d in arr:
		if typeof(d) != TYPE_DICTIONARY:
			continue
		var o := ExploreOption.new()
		o.label = str(d.get("label", ""))
		o.description = str(d.get("description", ""))
		o.condition = _condition_from_dict(d.get("condition"))
		o.hides_if_unmet = bool(d.get("hides_if_unmet", true))
		o.effect = _stat_from_cell(JSON.stringify(d.get("effect", {})))
		o.on_select_effects = _effects_from_cell(JSON.stringify(d.get("on_select_effects", [])))
		o.next_node_id = str(d.get("next_node_id", ""))
		o.branch_index = int(d.get("branch_index", 0))
		out.append(o)
	return out


# =========================================================
# 路径 / 扫描
# =========================================================

static func _scan_node_files(dir_path: String) -> Array:
	var out: Array = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if dir.current_is_dir() and not name.begins_with("."):
			var child := dir_path.path_join(name)
			if name == "nodes":
				_collect_tres(child, out)
			else:
				out.append_array(_scan_node_files(child))
		name = dir.get_next()
	dir.list_dir_end()
	return out


static func _collect_tres(dir_path: String, out: Array) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if dir.current_is_dir() and not name.begins_with("."):
			_collect_tres(dir_path.path_join(name), out)
		elif name.ends_with(".tres"):
			out.append(dir_path.path_join(name))
		name = dir.get_next()
	dir.list_dir_end()


static func _list_stages() -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(ROOT)
	if dir == null:
		return out
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if dir.current_is_dir() and not name.begins_with("."):
			out.append(name)
		name = dir.get_next()
	dir.list_dir_end()
	out.sort()
	return out


static func _stage_of(path: String) -> String:
	var marker := "Data/Tarot/"
	var at := path.find(marker)
	if at < 0:
		return ""
	var rest := path.substr(at + marker.length())
	var parts := rest.split("/")
	return parts[0] if parts.size() > 0 else ""


static func _type_of(res: Resource) -> String:
	if res is NarrativeNode:
		return "narrative"
	if res is ChoiceNode:
		return "choice"
	if res is BattleNode:
		return "battle"
	if res is ShopNode:
		return "shop"
	if res is SettlementNode:
		return "settlement"
	if res is CardCheckNode:
		return "card_check"
	return ""


static func _is_typed_path(path: String, type: String) -> bool:
	return path.find("/nodes/%s/" % type) >= 0


static func _csv_path(stage: String, type: String) -> String:
	return TABLES.path_join(stage).path_join("%s_nodes.csv" % type)


static func _node_path(stage: String, type: String, id: String) -> String:
	return ROOT.path_join(stage).path_join("nodes").path_join(type).path_join("%s.tres" % id)


static func _clean_orphans(stage: String, type: String, ids: Dictionary) -> int:
	var dir_path := ROOT.path_join(stage).path_join("nodes").path_join(type)
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return 0
	var removed := 0
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if not dir.current_is_dir() and name.ends_with(".tres"):
			var id := name.get_basename()
			if not ids.has(id):
				if DirAccess.remove_absolute(dir_path.path_join(name)) == OK:
					removed += 1
		name = dir.get_next()
	dir.list_dir_end()
	return removed


# =========================================================
# 小工具
# =========================================================

static func _json_or_empty(v) -> String:
	if v == null:
		return ""
	if typeof(v) == TYPE_DICTIONARY and v.is_empty():
		return ""
	if typeof(v) == TYPE_ARRAY and v.is_empty():
		return ""
	return JSON.stringify(v)


static func _parse_json_obj(cell) -> Dictionary:
	var s := str(cell).strip_edges()
	if s.is_empty():
		return {}
	var j := JSON.new()
	if j.parse(s) != OK:
		return {}
	return j.data if typeof(j.data) == TYPE_DICTIONARY else {}


static func _parse_json_arr(cell) -> Array:
	var s := str(cell).strip_edges()
	if s.is_empty():
		return []
	var j := JSON.new()
	if j.parse(s) != OK:
		return []
	return j.data if typeof(j.data) == TYPE_ARRAY else []


static func _json_array(v) -> String:
	return JSON.stringify(_array_of(v))


static func _array_of(v) -> Array:
	var out: Array = []
	if v == null:
		return out
	if typeof(v) == TYPE_STRING:
		var s := str(v).strip_edges()
		if s.is_empty():
			return out
		var parsed := _parse_json_arr(s)
		if not parsed.is_empty() or s.begins_with("["):
			return parsed
		out.append(s)
		return out
	for x in v:
		out.append(str(x))
	return out


static func _array_to_packed(v) -> PackedStringArray:
	return PackedStringArray(_array_of(v))


static func _json_array_paths(v) -> String:
	return JSON.stringify(_paths_of(v))


static func _paths_of(arr) -> Array:
	var out: Array = []
	if arr == null:
		return out
	for r in arr:
		var p := _path_of(r)
		if not p.is_empty():
			out.append(p)
	return out


static func _path_of(r) -> String:
	if r == null:
		return ""
	var p := str(r.resource_path)
	return p


static func _load_path(path: String) -> Resource:
	var p := path.strip_edges()
	if p.is_empty() or not ResourceLoader.exists(p):
		return null
	return load(p)


static func _load_cards(v) -> Array[CardData]:
	var out: Array[CardData] = []
	if v == null or typeof(v) != TYPE_ARRAY:
		return out
	for p in v:
		var r := _load_path(str(p))
		if r is CardData:
			out.append(r)
	return out


static func _int_cell(v) -> int:
	return int(str(v).strip_edges()) if not str(v).strip_edges().is_empty() else 0


static func _op_or_default(v: String) -> String:
	return v if not v.is_empty() else ">="


static func _int_dict(v) -> Dictionary:
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	for k in v.keys():
		out[str(k)] = int(v[k])
	return out


static func _float_dict(v) -> Dictionary:
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	for k in v.keys():
		out[str(k)] = float(v[k])
	return out
