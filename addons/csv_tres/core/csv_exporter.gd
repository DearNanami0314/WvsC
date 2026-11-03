class_name CsvExporter
extends RefCounted

# =========================================================
# 导出：某文件夹内的 .tres → CSV（主表 + 任意层级子表）
# 返回：{ "ok": bool, "error": String, "files": { "xxx.csv": Array[Array[String]] } }
# 子表模式（按优先级）：
#   dict    : {"dict":true, "columns":[...]}          → Array[Dictionary]（如 campaign.stages）
#   single  : {"single":true, "script":...}           → 单个子资源（如 CardData.special）
#   slot    : {"slot_fields":{名:字段名}, "wrap":...}  → 命名序列里的效果（如 special.{hold,trigger,active}_sequence）
#   资源列表: {"script":...}                           → Array[子资源]（如 StatusData.triggers）
#   效果列表: 无 script                                → Array[ConfiguredEffect]（如 Skill.effects）
# 孙表用 "link2" 指向上一级子表的 order
# 需在 编辑器 / headless(TOOLS) 下运行（res:// 目录可列举）
# =========================================================


static func export_schema(schema: Dictionary) -> Dictionary:
	var files := {}
	if schema.is_empty():
		return {"ok": false, "error": "schema 为空", "files": files}

	var folder: String = str(schema.get("folder", ""))
	var key: String = str(schema.get("key", "id"))
	var names := list_tres(folder)
	var info_map := _prop_info_map(str(schema.get("script", "")))
	var refs: Dictionary = schema.get("refs", {})
	var main_cols := CsvSchema.main_columns(schema)

	var all_children: Array = []
	_walk_children(schema.get("children", []), all_children)
	var rows_by_csv := {}
	var cols_by_csv := {}
	for ch in all_children:
		var cf := str(ch.get("csv", ""))
		rows_by_csv[cf] = []
		cols_by_csv[cf] = _child_columns_for(ch)

	var main_rows: Array = [main_cols.duplicate()]
	for fname in names:
		var res: Resource = load(folder + fname)
		if res == null:
			push_warning("[CsvExporter] 跳过无法加载: %s%s" % [folder, fname])
			continue
		var key_val := str(res.get(key))
		var row: Array = []
		for col in main_cols:
			row.append(_encode_field(res, str(col), info_map, refs))
		main_rows.append(row)
		_collect_children(res, key_val, "", schema.get("children", []), rows_by_csv)

	_sort_rows(main_rows)
	files[str(schema.get("csv", "table.csv"))] = main_rows

	for ch in all_children:
		var cf := str(ch.get("csv", ""))
		var cols: Array = cols_by_csv[cf]
		var rows: Array = rows_by_csv[cf]
		_sort_child_rows(rows, str(ch.get("link", "")), str(ch.get("link2", "")), str(ch.get("order", "")))
		var out_rows: Array = [cols]
		for d in rows:
			var arr: Array = []
			for col in cols:
				arr.append(str(d.get(str(col), "")))
			out_rows.append(arr)
		files[cf] = out_rows

	return {"ok": true, "error": "", "files": files}


## 列出文件夹内所有 .tres（仅文件名，已排序）
static func list_tres(folder: String) -> PackedStringArray:
	var out := PackedStringArray()
	var d := DirAccess.open(folder)
	if d == null:
		push_error("[CsvExporter] 无法打开目录: %s" % folder)
		return out
	d.list_dir_begin()
	var f := d.get_next()
	while f != "":
		if not d.current_is_dir() and f.ends_with(".tres"):
			out.append(f)
		f = d.get_next()
	d.list_dir_end()
	out.sort()
	return out


# =========================================================
# 子表递归收集
# =========================================================

static func _walk_children(children: Array, out: Array) -> void:
	for ch in children:
		out.append(ch)
		_walk_children(ch.get("children", []), out)


static func _child_columns_for(child: Dictionary) -> Array:
	var cols: Array = [str(child.get("link", "link"))]
	if child.has("link2"):
		cols.append(str(child.get("link2")))
	cols.append(str(child.get("order", "order")))
	if child.get("dict", false):
		for c in child.get("columns", []):
			cols.append(str(c))
		return cols
	if child.has("slot_fields"):
		cols.append(str(child.get("slot_col", "slot")))
		if child.has("branch_map"):
			cols.append("parent")
			cols.append("branch")
		_append_effect_cols(cols, child)
		return cols
	if child.has("branch_map") and not child.has("script"):
		cols.append("parent")
		cols.append("slot")
		_append_effect_cols(cols, child)
		return cols
	if child.has("script"):
		var gc_fields: Array = []
		for gc in child.get("children", []):
			if gc.has("field"):
				gc_fields.append(str(gc.get("field")))
			for v in gc.get("slot_fields", {}).values():
				gc_fields.append(str(v))
		for p in CsvSchema.exports_of(str(child.get("script"))):
			var n := str(p["name"])
			if n in gc_fields:
				continue
			cols.append(n)
		for f in child.get("refs", {}).keys():
			if not cols.has(str(f)):
				cols.append(str(f))
		return cols
	_append_effect_cols(cols, child)
	return cols


static func _append_effect_cols(cols: Array, child: Dictionary) -> void:
	cols.append(str(child.get("alias_col", "effect")))
	for vc in child.get("value_cols", []):
		cols.append(str(vc))
	for rc in child.get("ref_cols", {}).keys():
		cols.append(str(rc))
	var jc: String = str(child.get("json_col", ""))
	if not jc.is_empty():
		cols.append(jc)


static func _collect_children(res: Resource, link_val: String, link2_val: String, children: Array, rows_by_csv: Dictionary) -> void:
	for ch in children:
		var cf: String = str(ch.get("csv", ""))
		if not rows_by_csv.has(cf):
			continue
		var link: String = str(ch.get("link", "link"))
		var order_col: String = str(ch.get("order", "order"))

		if ch.get("dict", false):
			var arr = res.get(str(ch.get("field", "")))
			if arr is Array:
				var order := 0
				for d in arr:
					if not (d is Dictionary):
						continue
					order += 1
					var row := {}
					row[link] = link_val
					if ch.has("link2"):
						row[str(ch.get("link2"))] = link2_val
					row[order_col] = str(order)
					for c in ch.get("columns", []):
						row[str(c)] = str((d as Dictionary).get(str(c), ""))
					rows_by_csv[cf].append(row)
			continue

		if ch.get("single", false):
			var obj = res.get(str(ch.get("field", "")))
			if obj == null:
				continue
			var row := {}
			row[link] = link_val
			if ch.has("link2"):
				row[str(ch.get("link2"))] = link2_val
			row[order_col] = "1"
			var info_map := _prop_info_map(str(ch.get("script", "")))
			for col in _child_columns_for(ch):
				var c := str(col)
				if c == link or c == order_col or (ch.has("link2") and c == str(ch.get("link2"))):
					continue
				row[c] = _encode_field(obj, c, info_map, ch.get("refs", {}))
			rows_by_csv[cf].append(row)
			_collect_children(obj, link_val, "1", ch.get("children", []), rows_by_csv)
			continue

		if ch.has("slot_fields"):
			var slot_col: String = str(ch.get("slot_col", "slot"))
			for slot in ch.get("slot_fields", {}).keys():
				var seq = res.get(str(ch.get("slot_fields", {})[slot]))
				if seq == null:
					continue
				var effs = seq.get("effects")
				if not (effs is Array) or (effs as Array).is_empty():
					continue
				if ch.has("branch_map"):
					_emit_slot_effect_tree(
						effs, link_val, link2_val, str(slot), "", "", ch,
						rows_by_csv[cf], [0]
					)
					continue
				var order := 0
				for e in effs:
					if e == null:
						continue
					order += 1
					var row := {}
					row[link] = link_val
					if ch.has("link2"):
						row[str(ch.get("link2"))] = link2_val
					row[order_col] = str(order)
					row[slot_col] = str(slot)
					_effect_row(e, ch, row)
					rows_by_csv[cf].append(row)
			continue

		# 默认：资源列表 / 效果列表（Array）
		var items = res.get(str(ch.get("field", "")))
		if not (items is Array):
			continue
		# 控制流效果树（parent + slot 两列）
		if ch.has("branch_map") and not ch.has("script"):
			_emit_effect_tree(items, link_val, link2_val, "", "", ch, rows_by_csv[cf], [0])
			continue
		var order2 := 0
		for it in items:
			if it == null:
				continue
			order2 += 1
			var row := {}
			row[link] = link_val
			if ch.has("link2"):
				row[str(ch.get("link2"))] = link2_val
			row[order_col] = str(order2)
			if ch.has("script"):
				var info_map2 := _prop_info_map(str(ch.get("script", "")))
				for col in _child_columns_for(ch):
					var c := str(col)
					if c == link or c == order_col or (ch.has("link2") and c == str(ch.get("link2"))):
						continue
					row[c] = _encode_field(it, c, info_map2, ch.get("refs", {}))
			else:
				_effect_row(it, ch, row)
			rows_by_csv[cf].append(row)
			_collect_children(it, link_val, str(order2), ch.get("children", []), rows_by_csv)


## 递归输出效果树（控制流：conditional/sequence/repeat_until 的子效果）
## order 全局递增；parent = 父效果的 order；slot = 分支名（如 if_true/if_false）
static func _emit_effect_tree(items: Array, link_val: String, link2_val: String, parent_order: String, slot: String, ch: Dictionary, out: Array, counter: Array) -> void:
	for e in items:
		if e == null:
			continue
		counter[0] = int(counter[0]) + 1
		var my_order: int = int(counter[0])
		var row := {}
		row[str(ch.get("link", "link"))] = link_val
		if ch.has("link2"):
			row[str(ch.get("link2"))] = link2_val
		row[str(ch.get("order", "order"))] = str(my_order)
		row["parent"] = parent_order
		row["slot"] = slot
		_effect_row(e, ch, row)
		out.append(row)
		var alias := str(row.get(str(ch.get("alias_col", "effect")), ""))
		var bm: Dictionary = (ch.get("branch_map", {}) as Dictionary).get(alias, {})
		if bm.is_empty():
			continue
		var params: Dictionary = e.get("params") if e.get("params") else {}
		for s in bm.keys():
			var kids = params.get(str(bm[s]))
			if kids is Array and not (kids as Array).is_empty():
				_emit_effect_tree(kids, link_val, link2_val, str(my_order), str(s), ch, out, counter)


## 递归输出"按 phase 分组"的效果树（特殊牌子表）
## slot = hold/trigger/active；parent = 父效果 order；branch = if_true/if_false/body/seq
static func _emit_slot_effect_tree(items: Array, link_val: String, link2_val: String, slot: String, parent_order: String, branch: String, ch: Dictionary, out: Array, counter: Array) -> void:
	for e in items:
		if e == null:
			continue
		counter[0] = int(counter[0]) + 1
		var my_order: int = int(counter[0])
		var row := {}
		row[str(ch.get("link", "link"))] = link_val
		if ch.has("link2"):
			row[str(ch.get("link2"))] = link2_val
		row[str(ch.get("order", "order"))] = str(my_order)
		row[str(ch.get("slot_col", "slot"))] = slot
		row["parent"] = parent_order
		row["branch"] = branch
		_effect_row(e, ch, row)
		out.append(row)
		var alias := str(row.get(str(ch.get("alias_col", "effect")), ""))
		var bm: Dictionary = (ch.get("branch_map", {}) as Dictionary).get(alias, {})
		if bm.is_empty():
			continue
		var params: Dictionary = e.get("params") if e.get("params") else {}
		for s in bm.keys():
			var kids = params.get(str(bm[s]))
			if kids is Array and not (kids as Array).is_empty():
				_emit_slot_effect_tree(kids, link_val, link2_val, slot, str(my_order), str(s), ch, out, counter)


static func _effect_row(e, child: Dictionary, row: Dictionary) -> void:
	var alias_map: Dictionary = child.get("alias_map", {})
	var reverse := {}
	for a in alias_map.keys():
		reverse[str(alias_map[a])] = str(a)
	var params: Dictionary = e.get("params") if e.get("params") else {}
	var esp := str(e.get("effect_script_path"))
	row[str(child.get("alias_col", "effect"))] = reverse.get(esp, esp)
	var used := {}
	# 控制流分支参数由 parent/slot 子行承载，不能重复塞进 extra_params
	var alias_name := str(reverse.get(esp, esp))
	var bm: Dictionary = (child.get("branch_map", {}) as Dictionary).get(alias_name, {})
	for s in bm.keys():
		used[str(bm[s])] = true
	for vc in child.get("value_cols", []):
		var k: String = str(vc)
		row[k] = _encode_param(params.get(k))
		if params.has(k):
			used[k] = true
	for rc in child.get("ref_cols", {}).keys():
		var spec: Dictionary = child.get("ref_cols", {})[rc]
		var pv = params.get(str(spec.get("param", "")))
		row[str(rc)] = str(pv.get("id")) if pv != null else ""
		if params.has(str(spec.get("param", ""))):
			used[str(spec.get("param", ""))] = true
	var jc: String = str(child.get("json_col", ""))
	if not jc.is_empty():
		var leftover := {}
		for k in params.keys():
			if not used.has(k):
				leftover[k] = params[k]
		row[jc] = "" if leftover.is_empty() else JSON.stringify(leftover)


# =========================================================
# 字段编码
# =========================================================

static func _encode_field(res: Resource, col: String, info_map: Dictionary, refs: Dictionary) -> String:
	if refs.has(col):
		var spec: Dictionary = refs[col]
		var mode: String = str(spec.get("mode", "ref"))
		var vv = res.get(col)
		if mode == "path":
			return str(vv.resource_path) if vv != null else ""
		if mode == "json":
			if vv == null:
				return ""
			if vv is Dictionary and (vv as Dictionary).is_empty():
				return ""
			return JSON.stringify(vv)
		if mode == "ref_list":
			var by: String = str(spec.get("by", "id"))
			var ids: Array = []
			if vv is Array:
				for e in vv:
					if e != null:
						ids.append(str(e.get(by)))
			return "|".join(ids)
		return str(vv.get(str(spec.get("by", "id")))) if vv != null else ""
	if info_map.has(col):
		return CsvValueCodec.encode(res.get(col), info_map[col])
	return str(res.get(col))


static func _encode_param(v: Variant) -> String:
	if v == null:
		return ""
	match typeof(v):
		TYPE_BOOL:
			return "TRUE" if bool(v) else "FALSE"
		TYPE_INT:
			return str(int(v))
		TYPE_FLOAT:
			return str(float(v))
		_:
			return str(v)


static func _prop_info_map(script_path: String) -> Dictionary:
	var map := {}
	for p in CsvSchema.exports_of(script_path):
		map[str(p["name"])] = p
	return map


static func _sort_rows(rows: Array) -> void:
	if rows.size() <= 2:
		return
	var header: Array = rows[0]
	var body: Array = rows.slice(1)
	body.sort_custom(func(a, b): return str(a[0]) < str(b[0]))
	rows.clear()
	rows.append(header)
	rows.append_array(body)


static func _sort_child_rows(rows: Array, link: String, link2: String, order: String) -> void:
	if rows.size() <= 1:
		return
	rows.sort_custom(func(a, b):
		var la := str(a.get(link, ""))
		var lb := str(b.get(link, ""))
		if la != lb:
			return la < lb
		if not link2.is_empty():
			var l2a := str(a.get(link2, ""))
			var l2b := str(b.get(link2, ""))
			if l2a != l2b:
				return l2a < l2b
		return int(a.get(order, 0)) < int(b.get(order, 0)))
