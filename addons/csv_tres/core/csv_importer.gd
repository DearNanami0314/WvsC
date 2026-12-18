class_name CsvImporter
extends RefCounted

# =========================================================
# 导入：CSV（主表 + 任意层级子表）→ .tres
# 流程：解析 → 校验 → 预览 → 写入（dry_run 时只校验+预览）
# 子表模式见 CsvExporter 顶部注释；本文件与其对称。
# 关键：已存在的 .tres 是"load 后改字段再存"，保留 uid → 不断引用
# =========================================================

const CONFIGURED_EFFECT_SCRIPT := "res://CustomResources/configured_effect.gd"

# 单次导入期间的缓存（每次 import_schema 入口清空）
static var _res_cache: Dictionary = {}
static var _dir_key_index: Dictionary = {}


static func _reset_cache() -> void:
	_res_cache.clear()
	_dir_key_index.clear()


static func _load_res(path: String) -> Resource:
	if _res_cache.has(path):
		return _res_cache[path]
	var r: Resource = load(path) if ResourceLoader.exists(path) else null
	_res_cache[path] = r
	return r


static func _get_folder_index(folder: String, key: String) -> Dictionary:
	var ck := folder + "|" + key
	if _dir_key_index.has(ck):
		return _dir_key_index[ck]
	var idx := {}
	for f in CsvExporter.list_tres(folder):
		var r := _load_res(folder + f)
		if r != null:
			idx[str(r.get(key))] = folder + f
	_dir_key_index[ck] = idx
	return idx


## 严格解析 JSON 文本，返回 {ok, value, error}
static func _parse_json_strict(js: String) -> Dictionary:
	var parser := JSON.new()
	var err := parser.parse(js)
	if err != OK:
		return {"ok": false, "value": null,
			"error": "JSON 解析错误(行 %d): %s" % [parser.get_error_line(), parser.get_error_message()]}
	return {"ok": true, "value": parser.data, "error": ""}


static func import_schema(schema: Dictionary, tables_dir: String, dry_run: bool = false) -> Dictionary:
	_reset_cache()
	var report := {
		"ok": false, "errors": [], "changes": [],
		"preview": {"new": [], "changed": [], "unchanged": [], "orphans": []},
		"written": 0, "deleted": 0,
	}
	if schema.is_empty():
		report.errors.append("schema 为空")
		return report

	var key: String = str(schema.get("key", "id"))
	var folder: String = str(schema.get("folder", ""))
	var script_path: String = str(schema.get("script", ""))
	var refs: Dictionary = schema.get("refs", {})
	var main_cols := CsvSchema.main_columns(schema)
	var info_map := _prop_info_map(script_path)

	var main_path: String = _join(tables_dir, str(schema.get("csv", "")))
	var main_rows := CsvIO.read_file(main_path)
	if main_rows.is_empty():
		report.errors.append("读不到或空表: %s" % main_path)
		return report
	var main := CsvIO.to_dicts(main_rows)
	if not main.headers.has(key):
		report.errors.append("%s 缺列 '%s'" % [schema.get("csv", ""), key])

	var all_children: Array = []
	_walk_children(schema.get("children", []), all_children)
	var child_data := {}
	for ch in all_children:
		var cf := str(ch.get("csv", ""))
		var crow := CsvIO.read_file(_join(tables_dir, cf))
		child_data[cf] = CsvIO.to_dicts(crow) if not crow.is_empty() else {"headers": [], "rows": []}

	var seen_keys := {}
	for i in range(main.rows.size()):
		var r: Dictionary = main.rows[i]
		var line := i + 2
		var kv := str(r.get(key, "")).strip_edges()
		if kv.is_empty():
			report.errors.append("%s:%d 主键 '%s' 为空" % [schema.get("csv", ""), line, key])
			continue
		if seen_keys.has(kv):
			report.errors.append("%s:%d 主键重复: %s" % [schema.get("csv", ""), line, kv])
		seen_keys[kv] = true
		_validate_row(r, main_cols, info_map, refs, str(schema.get("csv", "")), line, report)

	_validate_children(seen_keys, schema.get("children", []), child_data, "", report)
	if not report.errors.is_empty():
		return report

	var script: Script = load(script_path)
	var existing := _existing_by_key(folder, key)
	var save_failed := false
	for r in main.rows:
		var kv := str(r.get(key, "")).strip_edges()
		# ★ 已存在的 key 必须复用其真实文件路径（文件名可能 ≠ {key}.tres，
		#   如塔罗卡 card_magician.tres 的 card_id 是 stage1_magician）。
		#   否则会误判为"新文件"并另存一份，导致重复。
		var path: String
		var is_new: bool
		if existing.has(kv):
			path = str(existing[kv])
			is_new = false
		else:
			path = _join(folder, str(schema.get("filename", "{key}.tres")).replace("{key}", kv))
			is_new = true
		var res: Resource = (script.new() if is_new else _load_res(path))
		var before := _snapshot(res, main_cols)
		_apply_main_row(res, r, key, main_cols, info_map, refs)
		_apply_children(res, kv, schema.get("children", []), child_data)
		if is_new:
			report.preview.new.append(kv)
		else:
			var diffs := _diff(before, _snapshot(res, main_cols), kv, key)
			if diffs.is_empty():
				report.preview.unchanged.append(kv)
			else:
				report.preview.changed.append(kv)
				report.changes.append_array(diffs)
		if not dry_run:
			var err := ResourceSaver.save(res, path)
			if err != OK:
				save_failed = true
				report.errors.append("写入失败 %s (err=%d)" % [path, err])
			else:
				report.written += 1
		existing.erase(kv)

	for kv in existing.keys():
		report.preview.orphans.append(kv)
		if not dry_run and not save_failed:
			DirAccess.remove_absolute(existing[kv])
			report.deleted += 1

	report.ok = report.errors.is_empty() and not save_failed
	return report


# =========================================================
# 校验
# =========================================================

static func _validate_row(r: Dictionary, cols: Array, info_map: Dictionary, refs: Dictionary, csv: String, line: int, report: Dictionary) -> void:
	for col in cols:
		var c := str(col)
		var cell := str(r.get(c, ""))
		if refs.has(c):
			var spec: Dictionary = refs[c]
			if str(spec.get("mode", "ref")) == "path":
				var p := cell.strip_edges()
				if not p.is_empty() and not ResourceLoader.exists(p):
					report.errors.append("%s:%d 资源路径不存在: %s" % [csv, line, p])
				continue
			if str(spec.get("mode", "ref")) == "json":
				var js := cell.strip_edges()
				if js.is_empty():
					continue
				var jp := _parse_json_strict(js)
				if not jp.ok:
					report.errors.append("%s:%d 字段 %s JSON 无效: %s" % [csv, line, c, jp.error])
				elif not (jp.value is Dictionary or jp.value is Array):
					report.errors.append("%s:%d 字段 %s JSON 顶层必须是对象或数组" % [csv, line, c])
				continue
			var by: String = str(spec.get("by", "id"))
			for idv in CsvValueCodec.split_multi(cell):
				if _find_path(str(spec.get("folder", "")), by, str(idv)).is_empty():
					report.errors.append("%s:%d 引用 %s='%s' 不存在" % [csv, line, c, idv])
		elif info_map.has(c):
			var d := CsvValueCodec.decode(cell, info_map[c])
			if not d.ok:
				report.errors.append("%s:%d 字段 %s: %s" % [csv, line, c, d.error])


static func _validate_children(parent_keys: Dictionary, children: Array, child_data: Dictionary, link2_val: String, report: Dictionary) -> void:
	for ch in children:
		var cf: String = str(ch.get("csv", ""))
		var cd: Dictionary = child_data.get(cf, {"rows": []})
		if cd.rows.is_empty():
			continue
		var link: String = str(ch.get("link", ""))
		var link2: String = str(ch.get("link2", ""))
		var child_script: String = str(ch.get("script", ""))
		var cinfo := _prop_info_map(child_script) if (not child_script.is_empty()) and ch.get("single", false) == false else {}
		var alias_map: Dictionary = ch.get("alias_map", {})
		for i in range(cd.rows.size()):
			var r: Dictionary = cd.rows[i]
			var line := i + 2
			var lv := str(r.get(link, "")).strip_edges()
			if not parent_keys.has(lv):
				report.errors.append("%s:%d %s='%s' 在上级表中不存在" % [cf, line, link, lv])
			if not link2.is_empty() and str(r.get(link2, "")).strip_edges() != link2_val:
				report.errors.append("%s:%d %s 与上级 order 不匹配" % [cf, line, link2])
			if ch.get("dict", false):
				continue
			if ch.get("single", false):
				if not child_script.is_empty():
					for col in cinfo.keys():
						var d := CsvValueCodec.decode(str(r.get(str(col), "")), cinfo[col])
						if not d.ok:
							report.errors.append("%s:%d 字段 %s: %s" % [cf, line, col, d.error])
			elif ch.has("slot_fields"):
				var alias := str(r.get(str(ch.get("alias_col", "")), "")).strip_edges()
				if not alias_map.has(alias):
					report.errors.append("%s:%d 效果别名 '%s' 无效；可选: %s" % [cf, line, alias, ", ".join(alias_map.keys())])
			elif not child_script.is_empty():
				for col in cinfo.keys():
					var d := CsvValueCodec.decode(str(r.get(str(col), "")), cinfo[col])
					if not d.ok:
						report.errors.append("%s:%d 字段 %s: %s" % [cf, line, col, d.error])
			else:
				var alias := str(r.get(str(ch.get("alias_col", "")), "")).strip_edges()
				if not alias_map.has(alias):
					report.errors.append("%s:%d 效果别名 '%s' 无效；可选: %s" % [cf, line, alias, ", ".join(alias_map.keys())])
			# 参数级校验（如 condition 表达式语法 / info 字段名）
			var jc: String = str(ch.get("json_col", ""))
			if not jc.is_empty():
				var js := str(r.get(jc, "")).strip_edges()
				if not js.is_empty():
					var jp := _parse_json_strict(js)
					if not jp.ok:
						report.errors.append("%s:%d 字段 %s JSON 无效: %s" % [cf, line, jc, jp.error])
					elif not (jp.value is Dictionary):
						report.errors.append("%s:%d 字段 %s JSON 顶层必须是对象" % [cf, line, jc])
					else:
						var parsed: Dictionary = jp.value
						for pk in parsed.keys():
							var perr := CsvSchema.validate_param(str(pk), str(parsed[pk]))
							if not perr.is_empty():
								report.errors.append("%s:%d 参数 %s: %s" % [cf, line, pk, perr])
			for rc in ch.get("ref_cols", {}).keys():
				var rid := str(r.get(str(rc), "")).strip_edges()
				if rid.is_empty():
					continue
				var spec: Dictionary = ch.get("ref_cols", {})[rc]
				var rp: String = _join(str(spec.get("folder", "")), rid + ".tres")
				if not ResourceLoader.exists(rp):
					report.errors.append("%s:%d %s='%s' 引用不存在: %s" % [cf, line, rc, rid, rp])


# =========================================================
# 构建
# =========================================================

static func _apply_main_row(res: Resource, r: Dictionary, key: String, cols: Array, info_map: Dictionary, refs: Dictionary) -> void:
	for col in cols:
		var c := str(col)
		var cell := str(r.get(c, ""))
		if c == key:
			res.set(c, cell.strip_edges())
			continue
		if refs.has(c):
			var resolved = _resolve_refs(cell, refs[c])
			# JSON 字段为空时 _resolve_refs 返回 {}；若目标属性是数组，改用 []
			if resolved is Dictionary and (resolved as Dictionary).is_empty():
				if res.get(c) is Array:
					resolved = []
			_assign(res, c, resolved)
		elif info_map.has(c):
			var d := CsvValueCodec.decode(cell, info_map[c])
			if d.ok:
				_assign(res, c, d.value)


static func _apply_children(parent_obj: Object, parent_key: String, children: Array, child_data: Dictionary) -> void:
	for ch in children:
		_apply_child(parent_obj, parent_key, "", ch, child_data)


static func _apply_child(parent_obj: Object, parent_key: String, link2_val: String, ch: Dictionary, child_data: Dictionary) -> void:
	var cf: String = str(ch.get("csv", ""))
	var cd: Dictionary = child_data.get(cf, {"rows": []})
	var link: String = str(ch.get("link", ""))
	var link2: String = str(ch.get("link2", ""))
	var order_col: String = str(ch.get("order", "order"))

	# 收集本父行
	var rows: Array = []
	for r in cd.rows:
		if str(r.get(link, "")).strip_edges() != parent_key:
			continue
		if not link2.is_empty() and str(r.get(link2, "")).strip_edges() != link2_val:
			continue
		rows.append(r)
	rows.sort_custom(func(a, b): return int(a.get(order_col, 0)) < int(b.get(order_col, 0)))

	var field: String = str(ch.get("field", ""))

	if ch.get("dict", false):
		var arr: Array = []
		for r in rows:
			var d := {}
			for c in ch.get("columns", []):
				d[str(c)] = str(r.get(str(c), ""))
			arr.append(d)
		_assign_array(parent_obj, field, arr)
		return

	if ch.get("single", false):
		if rows.is_empty():
			parent_obj.set(field, null)
			return
		var obj := _build_single_resource(str(ch.get("script", "")), rows[0], parent_key, "1", ch, child_data)
		parent_obj.set(field, obj)
		return

	if ch.has("slot_fields"):
		var by_slot := {}
		for r in rows:
			var slot := str(r.get(str(ch.get("slot_col", "slot")), "")).strip_edges()
			if not by_slot.has(slot):
				by_slot[slot] = []
			by_slot[slot].append(r)
		for slot in ch.get("slot_fields", {}).keys():
			var sfield: String = str(ch.get("slot_fields", {})[slot])
			var srows: Array = by_slot.get(str(slot), [])
			if srows.is_empty():
				parent_obj.set(sfield, null)
				continue
			var effects: Array = []
			if ch.has("branch_map"):
				effects = _build_slot_effect_tree(srows, "", "", ch)
			else:
				for r in srows:
					effects.append(_build_effect(r, ch))
			var wrap_script: String = str(ch.get("wrap_script", ""))
			if wrap_script.is_empty():
				parent_obj.set(sfield, effects)
			else:
				var seq: Resource = (load(wrap_script) as Script).new()
				_assign_array(seq, "effects", effects)
				parent_obj.set(sfield, seq)
		return

	# 效果列表（支持嵌套控制流）
	if not ch.has("script") and ch.has("branch_map"):
		_assign_array(parent_obj, field, _build_effect_tree(rows, "", "", ch))
		return

	# 资源列表 / 效果列表
	var items: Array = []
	for r in rows:
		if ch.has("script"):
			items.append(_build_single_resource(str(ch.get("script", "")), r, parent_key, str(r.get(order_col, "")), ch, child_data))
		else:
			items.append(_build_effect(r, ch))
	_assign_array(parent_obj, field, items)


## 递归构建"按 phase 分组"的效果树（特殊牌子表：slot=hold/trigger/active）
## parent = 父效果的 order；branch = 分支名（if_true/if_false/body/seq）
static func _build_slot_effect_tree(rows: Array, parent_order: String, branch: String, ch: Dictionary) -> Array:
	var mine: Array = []
	for r in rows:
		if str(r.get("parent", "")).strip_edges() != parent_order:
			continue
		if str(r.get("branch", "")).strip_edges() != branch:
			continue
		mine.append(r)
	var order_field: String = str(ch.get("order", "order"))
	mine.sort_custom(func(a, b): return int(a.get(order_field, 0)) < int(b.get(order_field, 0)))

	var result: Array = []
	for r in mine:
		var ce := _build_effect(r, ch)
		var alias := str(r.get(str(ch.get("alias_col", "effect")), "")).strip_edges()
		var bm: Dictionary = (ch.get("branch_map", {}) as Dictionary).get(alias, {})
		if not bm.is_empty():
			var params: Dictionary = ce.get("params") if ce.get("params") else {}
			for s in bm.keys():
				var kids := _build_slot_effect_tree(rows, str(r.get(order_field, "")).strip_edges(), str(s), ch)
				if not kids.is_empty():
					params[str(bm[s])] = kids
			ce.set("params", params)
		result.append(ce)
	return result


## 递归构建效果树（控制流）：按 parent/slot 收集子效果并写入 params 对应键
static func _build_effect_tree(rows: Array, parent_order: String, slot: String, ch: Dictionary) -> Array:
	var mine: Array = []
	for r in rows:
		if str(r.get("parent", "")).strip_edges() != parent_order:
			continue
		if str(r.get("slot", "")).strip_edges() != slot:
			continue
		mine.append(r)
	var order_field: String = str(ch.get("order", "order"))
	mine.sort_custom(func(a, b): return int(a.get(order_field, 0)) < int(b.get(order_field, 0)))

	var result: Array = []
	for r in mine:
		var ce := _build_effect(r, ch)
		var alias := str(r.get(str(ch.get("alias_col", "effect")), "")).strip_edges()
		var bm: Dictionary = (ch.get("branch_map", {}) as Dictionary).get(alias, {})
		if not bm.is_empty():
			var params: Dictionary = ce.get("params") if ce.get("params") else {}
			for s in bm.keys():
				var kids := _build_effect_tree(rows, str(r.get(order_field, "")).strip_edges(), str(s), ch)
				if not kids.is_empty():
					params[str(bm[s])] = kids
			ce.set("params", params)
		result.append(ce)
	return result


static func _build_single_resource(script_path: String, r: Dictionary, parent_key: String, order_val: String, ch: Dictionary, child_data: Dictionary) -> Resource:
	var item: Resource = (load(script_path) as Script).new()
	for col in CsvSchema.exports_of(script_path):
		var c := str(col["name"])
		var d := CsvValueCodec.decode(str(r.get(c, "")), col)
		if d.ok:
			_assign(item, c, d.value)
	for rc in ch.get("refs", {}).keys():
		_assign(item, str(rc), _resolve_refs(str(r.get(str(rc), "")), ch.get("refs", {})[rc]))
	for gc in ch.get("children", []):
		_apply_child(item, parent_key, order_val, gc, child_data)
	return item


static func _build_effect(r: Dictionary, ch: Dictionary) -> Resource:
	var ce: Resource = (load(CONFIGURED_EFFECT_SCRIPT) as Script).new()
	var alias := str(r.get(str(ch.get("alias_col", "")), "")).strip_edges()
	ce.set("effect_script_path", str(ch.get("alias_map", {}).get(alias, "")))
	var params := {}
	for vc in ch.get("value_cols", []):
		var k := str(vc)
		var cell := str(r.get(k, "")).strip_edges()
		if cell.is_empty():
			continue
		params[k] = _typed_param(cell)
	for rc in ch.get("ref_cols", {}).keys():
		var spec: Dictionary = ch.get("ref_cols", {})[rc]
		var rid := str(r.get(str(rc), "")).strip_edges()
		if rid.is_empty():
			continue
		params[str(spec.get("param", ""))] = load(_join(str(spec.get("folder", "")), rid + ".tres"))
	var jc: String = str(ch.get("json_col", ""))
	if not jc.is_empty():
		var js := str(r.get(jc, "")).strip_edges()
		if not js.is_empty():
			var jp := _parse_json_strict(js)
			if not jp.ok:
				push_error("[CsvImporter] 无效 JSON (%s): %s" % [jc, jp.error])
			elif jp.value is Dictionary:
				var parsed: Dictionary = jp.value
				for k in parsed.keys():
					params[k] = _normalize_json(parsed[k])
	ce.set("params", params)
	return ce


## JSON.parse_string 会把数字一律解析为 float；这里把"整数值 float"还原为 int，
## 以保证与原始 .tres（int 参数）往返一致。
static func _normalize_json(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT:
			return int(v) if (v == floor(v) and absf(v) < 1e15) else v
		TYPE_ARRAY:
			var out: Array = []
			for e in v:
				out.append(_normalize_json(e))
			return out
		TYPE_DICTIONARY:
			var outd := {}
			for k in v.keys():
				outd[k] = _normalize_json(v[k])
			return outd
		_:
			return v


# =========================================================
# 赋值辅助
# =========================================================

static func _assign(obj, field: String, value) -> void:
	if value is Array:
		_assign_array(obj, field, value)
		return
	obj.set(field, value)


static func _assign_array(obj, field: String, items: Array) -> void:
	var holder = obj.get(field)
	if holder is Array:
		holder.clear()
		for it in items:
			holder.append(it)
		obj.set(field, holder)
	else:
		obj.set(field, items)


static func _resolve_refs(cell: String, spec: Dictionary) -> Variant:
	var folder: String = str(spec.get("folder", ""))
	var mode: String = str(spec.get("mode", "ref"))
	if mode == "path":
		var p := cell.strip_edges()
		return _load_res(p) if not p.is_empty() else null
	if mode == "json":
		var js := cell.strip_edges()
		if js.is_empty():
			return {}
		var jp := _parse_json_strict(js)
		if not jp.ok:
			push_error("[CsvImporter] 无效 JSON: %s" % jp.error)
			return {}
		return _normalize_json(jp.value)
	var by: String = str(spec.get("by", "id"))
	if mode == "ref_list":
		var out: Array = []
		for idv in CsvValueCodec.split_multi(cell):
			var p2 := _find_path(folder, by, str(idv))
			out.append(load(p2) if not p2.is_empty() else null)
		return out
	var one := cell.strip_edges()
	if one.is_empty():
		return null
	var p := _find_path(folder, by, one)
	return load(p) if not p.is_empty() else null


## 按 key 值在文件夹里找 .tres 路径（先试 <id>.tres，否则扫描目录比对 key 字段）
static func _find_path(folder: String, key: String, idv: String) -> String:
	var direct := _join(folder, idv + ".tres")
	if ResourceLoader.exists(direct):
		return direct
	return str(_get_folder_index(folder, key).get(idv, ""))


static func _typed_param(cell: String) -> Variant:
	var k := cell.strip_edges()
	var lower := k.to_lower()
	if lower == "true":
		return true
	if lower == "false":
		return false
	if k.is_valid_int():
		return int(k)
	if k.is_valid_float():
		return float(k)
	return k


# =========================================================
# 杂项
# =========================================================

static func _walk_children(children: Array, out: Array) -> void:
	for ch in children:
		out.append(ch)
		_walk_children(ch.get("children", []), out)


static func _existing_by_key(folder: String, key: String) -> Dictionary:
	return _get_folder_index(folder, key).duplicate()


static func _snapshot(res: Resource, cols: Array) -> Dictionary:
	var snap := {}
	for col in cols:
		snap[str(col)] = var_to_str(res.get(str(col)))
	return snap


static func _diff(before: Dictionary, after: Dictionary, key_val: String, key: String) -> Array:
	var out: Array = []
	for f in after.keys():
		if f == key:
			continue
		if str(before.get(f, "")) != str(after.get(f, "")):
			out.append({"file": key_val, "field": f, "old": str(before.get(f, "")), "new": str(after.get(f, ""))})
	return out


static func _prop_info_map(script_path: String) -> Dictionary:
	var map := {}
	for p in CsvSchema.exports_of(script_path):
		map[str(p["name"])] = p
	return map


static func _join(dir: String, file: String) -> String:
	return (dir + file) if dir.ends_with("/") else (dir + "/" + file)
