extends RefCounted

# =========================================================
# 详情图标注册表 (Demo 1.9-P1)
# 职责：统一"对象 → 图标"的解析与占位图回退
# 约定：占位图由策划放在 res://Art/占位/；找不到时回退到已有通用美术
# =========================================================

const CARD_PLACEHOLDER := "res://Art/占位/卡牌.png"
const STATUS_PLACEHOLDER := "res://Art/占位/状态.png"
const GENERIC_PLACEHOLDER := "res://Art/占位/通用.png"
const SKILL_PLACEHOLDER := "res://Art/占位/技能.png"
const MONSTER_PLACEHOLDER := "res://Art/占位/怪物.png"

## 回退（占位图尚未导入时）
const CARD_FALLBACK := "res://Art/UI/new_bakground.png"
const STATUS_FALLBACK := "res://Art/Status/vulnerable.png"

## 状态 id → 图标路径（与 StatusBarUI 保持一致）
const STATUS_ICONS := {
	"block": "res://Art/Status/block.png",
	"avalon_protection": "res://Art/Status/avalon_protection.png",
	"berserk": "res://Art/Status/berserk.png",
	"divine_shield": "res://Art/Status/divine_shield.png",
	"fraying": "res://Art/Status/fraying.png",
	"poison": "res://Art/Status/poison.png",
	"pressure": "res://Art/Status/pressure.png",
	"strength": "res://Art/Status/strength.png",
	"suppress": "res://Art/Status/suppress.png",
	"thorns": "res://Art/Status/thorns.png",
	"vigor": "res://Art/Status/vigor.png",
	"vulnerable": "res://Art/Status/vulnerable.png",
	"weakness": "res://Art/Status/vulnerable.png",
	"resistance": "res://Art/Status/avalon_protection.png",
	"immunity": "res://Art/Status/divine_shield.png",
	"undying_spirit": "res://Art/Status/berserk.png",
}

static var _cache: Dictionary = {}


# =========================================================
# 公开接口
# =========================================================

static func card_icon(card) -> Texture2D:
	if card != null and card.get("art") is Texture2D:
		return card.art
	return _load_first([CARD_PLACEHOLDER, CARD_FALLBACK])


static func status_icon(status_id: String) -> Texture2D:
	var path := str(STATUS_ICONS.get(status_id, ""))
	if not path.is_empty():
		var tex := _load(path)
		if tex != null:
			return tex
	return _load_first([STATUS_PLACEHOLDER, STATUS_FALLBACK])


static func card_status_icon(data = null) -> Texture2D:
	if data != null:
		var path := str(data.icon_path).strip_edges()
		if not path.is_empty():
			var tex := _load(path)
			if tex != null:
				return tex
	return _load_first([GENERIC_PLACEHOLDER, STATUS_FALLBACK])


static func skill_icon(data = null) -> Texture2D:
	if data != null:
		var path := str(data.get("icon_path")).strip_edges()
		if not path.is_empty():
			var tex := _load(path)
			if tex != null:
				return tex
	return _load_first([SKILL_PLACEHOLDER, GENERIC_PLACEHOLDER, STATUS_FALLBACK])


static func trait_icon(data = null) -> Texture2D:
	if data != null:
		var path := str(data.icon_path).strip_edges()
		if not path.is_empty():
			var tex := _load(path)
			if tex != null:
				return tex
	return _load_first([GENERIC_PLACEHOLDER, MONSTER_PLACEHOLDER, STATUS_FALLBACK])


static func companion_icon(data = null) -> Texture2D:
	if data != null:
		var path := str(data.icon_path).strip_edges()
		if not path.is_empty():
			var tex := _load(path)
			if tex != null:
				return tex
	return _load_first([GENERIC_PLACEHOLDER, STATUS_FALLBACK])


static func environment_icon(data = null) -> Texture2D:
	if data != null and data.get("icon") is Texture2D:
		return data.icon
	return _load_first([GENERIC_PLACEHOLDER, STATUS_FALLBACK])


static func buff_icon(data = null) -> Texture2D:
	if data != null:
		var path := str(data.icon_path).strip_edges()
		if not path.is_empty():
			var tex := _load(path)
			if tex != null:
				return tex
	return _load_first([GENERIC_PLACEHOLDER, STATUS_FALLBACK])


static func monster_icon() -> Texture2D:
	return _load_first([MONSTER_PLACEHOLDER, GENERIC_PLACEHOLDER, STATUS_FALLBACK])


static func generic_icon() -> Texture2D:
	return _load_first([GENERIC_PLACEHOLDER, STATUS_FALLBACK])


# =========================================================
# 内部实现
# =========================================================

static func _load_first(paths: Array) -> Texture2D:
	for path in paths:
		var tex := _load(str(path))
		if tex != null:
			return tex
	return null


static func _load(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _cache.has(path):
		return _cache[path]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		var res = load(path)
		if res is Texture2D:
			tex = res
	_cache[path] = tex
	return tex
