class_name CsvIO
extends RefCounted

# =========================================================
# CSV 读写 (RFC4180 风格)
# 职责：解析/序列化 CSV 文本（支持引号、逗号、换行、双引号转义、UTF-8 BOM）
# 说明：工具内部全部用 Array[Array[String]]（行 → 单元格）表示
# =========================================================


## 解析 CSV 文本 → Array[Array[String]]
static func parse(text: String) -> Array:
	var rows: Array = []
	var row: Array = []
	var field := ""
	var in_quotes := false
	var n := text.length()
	var i := 0
	# 跳过 UTF-8 BOM
	if n > 0 and text.unicode_at(0) == 0xFEFF:
		i = 1
	while i < n:
		var ch := text[i]
		if in_quotes:
			if ch == "\"":
				if i + 1 < n and text[i + 1] == "\"":
					field += "\""
					i += 2
					continue
				in_quotes = false
				i += 1
				continue
			field += ch
			i += 1
			continue
		if ch == "\"":
			in_quotes = true
			i += 1
		elif ch == ",":
			row.append(field)
			field = ""
			i += 1
		elif ch == "\r":
			row.append(field)
			field = ""
			rows.append(row)
			row = []
			i += 2 if (i + 1 < n and text[i + 1] == "\n") else 1
		elif ch == "\n":
			row.append(field)
			field = ""
			rows.append(row)
			row = []
			i += 1
		else:
			field += ch
			i += 1
	if not field.is_empty() or not row.is_empty():
		row.append(field)
		rows.append(row)
	# 去掉末尾的纯空行
	while not rows.is_empty():
		var last: Array = rows[rows.size() - 1]
		var all_empty := true
		for c in last:
			if not str(c).is_empty():
				all_empty = false
				break
		if all_empty:
			rows.remove_at(rows.size() - 1)
		else:
			break
	return rows


## 序列化 Array[Array[String]] → CSV 文本（CRLF 行尾，带 BOM 便于 Excel）
static func stringify(rows: Array, with_bom: bool = true) -> String:
	var out := ""
	for r in rows:
		var cells: Array = []
		for c in r:
			cells.append(_escape(str(c)))
		out += ",".join(cells) + "\r\n"
	return ("\uFEFF" + out) if with_bom else out


## 读文件 → Array[Array[String]]（不存在返回空数组）
static func read_file(path: String) -> Array:
	if not FileAccess.file_exists(path):
		return []
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return []
	var text := f.get_as_text()
	f.close()
	return parse(text)


## 写文件（返回是否成功）；父目录不存在时自动创建（支持子文件夹分组）
static func write_file(path: String, rows: Array) -> bool:
	var dir := path.get_base_dir()
	if not dir.is_empty() and not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("[CsvIO] 无法写入: %s" % path)
		return false
	f.store_string(stringify(rows))
	f.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	if DirAccess.rename_absolute(tmp, path) != OK:
		push_error("[CsvIO] 无法替换文件: %s" % path)
		return false
	return true


# -------------------------
# 行↔字典 辅助
# -------------------------

## 首行作为表头 → 返回 {headers: Array[String], rows: Array[Dictionary]}
## 跳过空行；重复/空表头会保留（由调用方校验）
static func to_dicts(rows: Array) -> Dictionary:
	if rows.is_empty():
		return {"headers": [], "rows": []}
	var headers: Array = rows[0]
	var out: Array = []
	for i in range(1, rows.size()):
		var r: Array = rows[i]
		var d := {}
		for c in range(headers.size()):
			d[str(headers[c])] = str(r[c]) if c < r.size() else ""
		out.append(d)
	return {"headers": headers, "rows": out}


## 把 cells 转义为 CSV 单元格
static func _escape(s: String) -> String:
	if s.contains(",") or s.contains("\"") or s.contains("\n") or s.contains("\r"):
		return "\"" + s.replace("\"", "\"\"") + "\""
	return s
