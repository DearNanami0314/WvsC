class_name CsvValueCodec
extends RefCounted

# =========================================================
# 值编解码：CSV 单元格字符串 ↔ Godot 值
# 支持：int/float/bool/String/PackedStringArray/枚举/数组(多值,|分隔)
# 返回统一为 { "ok": bool, "value": Variant, "error": String }
# =========================================================


## 属性信息 → 编码为单元格字符串
static func encode(value: Variant, info: Dictionary) -> String:
	if value == null:
		return ""
	var t: int = int(info.get("type", TYPE_NIL))
	var hint: int = int(info.get("hint", PROPERTY_HINT_NONE))
	var hint_string: String = str(info.get("hint_string", ""))

	if hint == PROPERTY_HINT_ENUM and t == TYPE_INT:
		var names := enum_names(hint_string)
		var idx: int = int(value)
		if idx >= 0 and idx < names.size():
			return names[idx]
		return str(idx)

	match t:
		TYPE_BOOL:
			return "TRUE" if bool(value) else "FALSE"
		TYPE_INT:
			return str(int(value))
		TYPE_FLOAT:
			return str(float(value))
		TYPE_STRING, TYPE_STRING_NAME:
			return str(value)
		TYPE_PACKED_STRING_ARRAY:
			return "|".join(PackedStringArray(value))
		TYPE_ARRAY:
			return encode_array(value, str(hint_string))
		_:
			return str(value)


## 单元格字符串 → Godot 值（按属性类型）
static func decode(cell: String, info: Dictionary) -> Dictionary:
	var t: int = int(info.get("type", TYPE_NIL))
	var hint: int = int(info.get("hint", PROPERTY_HINT_NONE))
	var hint_string: String = str(info.get("hint_string", ""))
	var field: String = str(info.get("name", "?"))

	if hint == PROPERTY_HINT_ENUM and t == TYPE_INT:
		var names := enum_names(hint_string)
		var key := cell.strip_edges()
		if key.is_empty():
			return _ok(0)
		if key.is_valid_int():
			return _ok(int(key))
		var idx := names.find(key)
		if idx < 0:
			return _err("枚举值 '%s' 无效；可选: %s" % [key, ", ".join(names)])
		return _ok(idx)

	match t:
		TYPE_BOOL:
			var k := cell.strip_edges().to_lower()
			if k.is_empty() or k == "false" or k == "0" or k == "no" or k == "n":
				return _ok(false)
			if k == "true" or k == "1" or k == "yes" or k == "y":
				return _ok(true)
			return _err("布尔值 '%s' 无效；请填 TRUE/FALSE" % cell)
		TYPE_INT:
			var k := cell.strip_edges()
			if k.is_empty():
				return _ok(0)
			if not k.is_valid_int():
				return _err("整数 '%s' 无效" % cell)
			return _ok(int(k))
		TYPE_FLOAT:
			var k := cell.strip_edges()
			if k.is_empty():
				return _ok(0.0)
			if not k.is_valid_float():
				return _err("小数 '%s' 无效" % cell)
			return _ok(float(k))
		TYPE_STRING, TYPE_STRING_NAME:
			return _ok(cell)
		TYPE_PACKED_STRING_ARRAY:
			var parts := PackedStringArray()
			for p in cell.split("|", false):
				var s := p.strip_edges()
				if not s.is_empty():
					parts.append(s)
			return _ok(parts)
		TYPE_ARRAY:
			return decode_array(cell, hint_string)
		_:
			# 未识别类型：按字符串返回（由引用/子表逻辑处理）
			return _ok(cell)


## 数组编码（多值用 | 分隔；元素类型来自 hint_string，如 int/float/Vector2）
static func encode_array(value, elem_type: String) -> String:
	var parts: Array = []
	for v in value:
		match elem_type:
			"Vector2":
				parts.append("%.1f,%.1f" % [v.x, v.y])
			_:
				parts.append(str(v))
	return "|".join(parts)


## 数组解码（cell → 无类型 Array；调用方用强类型赋值辅助塞回）
static func decode_array(cell: String, elem_type: String) -> Dictionary:
	var out: Array = []
	var trimmed := cell.strip_edges()
	if trimmed.is_empty():
		return _ok(out)
	for p in trimmed.split("|", false):
		var s := p.strip_edges()
		match elem_type:
			"int":
				if not s.is_valid_int():
					return _err("数组元素 '%s' 不是整数" % s)
				out.append(int(s))
			"float":
				if not s.is_valid_float():
					return _err("数组元素 '%s' 不是小数" % s)
				out.append(float(s))
			"Vector2":
				var xy := s.split(",")
				if xy.size() != 2 or not xy[0].strip_edges().is_valid_float() or not xy[1].strip_edges().is_valid_float():
					return _err("Vector2 元素 '%s' 格式应为 x,y" % s)
				out.append(Vector2(float(xy[0]), float(xy[1])))
			_:
				out.append(s)
	return _ok(out)


## 拆分多值单元格（用 | 分隔）
static func split_multi(cell: String) -> Array:
	var out: Array = []
	for p in cell.split("|", false):
		var s := p.strip_edges()
		if not s.is_empty():
			out.append(s)
	return out


## 解析枚举名列表（Godot @export_enum 的 hint_string 为 "A,B,C"）
static func enum_names(hint_string: String) -> PackedStringArray:
	var out := PackedStringArray()
	for raw in hint_string.split(","):
		var s := raw.strip_edges()
		if s.is_empty():
			continue
		# 形如 "名字:值" 的写法（hint 携带数字）→ 取冒号前
		var colon := s.find(":")
		if colon >= 0:
			s = s.substr(0, colon)
		out.append(s)
	return out


static func _ok(v: Variant) -> Dictionary:
	return {"ok": true, "value": v, "error": ""}


static func _err(msg: String) -> Dictionary:
	return {"ok": false, "value": null, "error": msg}
