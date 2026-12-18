@tool
class_name StatusBarUI
extends GridContainer

# =========================================================
# 状态栏 UI — 在角色/敌人下方显示状态图标
# 护甲(block)作为虚拟状态显示在第一位
# 层数文字显示在图标右下角
# 超过 ICONS_PER_ROW 个自动换行到下一行继续显示
# =========================================================
# @tool 模式下：检查器里改 debug_statuses 即可实时预览
# 运行时：_target != null 则用真实数据覆盖 debug 数据
# =========================================================
# 尺寸说明：ABSOLUTE_ICON_PX / ABSOLUTE_FONT_PX 是屏幕绝对像素
# （通过 _get_eff_scale() 反向补偿父级 scale）
# — 无论被实例化到什么 scale 的父场景，屏幕呈现大小都一致
# 调整方法：直接改下方 const，所有场景立即生效。
# =========================================================

# === 尺寸参数（改这里即可，无需检查器） ===
const ABSOLUTE_ICON_PX := 100.0  # 图标屏幕像素大小
const ABSOLUTE_FONT_PX := 20.0  # 层数文字屏幕像素大小
const ICONS_PER_ROW := 5        # 每行最多显示的图标数量，超过自动换行

const DETAIL_HOVER := preload("res://Core/Details/detail_hover.gd")
const STATUS_DETAIL := preload("res://Core/Details/builders/status_detail_builder.gd")

# 检查器调试用 — 无 _target 时（编辑器中或未调用 setup）的模拟状态
@export var debug_statuses: Array[StatusBarEntry] = []

var _target: Node = null
var _last_debug_sig: String = ""

# 状态ID → 图标路径
var status_icon_map: Dictionary = {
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

func _ready() -> void:
	columns = ICONS_PER_ROW
	if Engine.is_editor_hint():
		var p := get_parent()
		if p == null or p is Viewport:
			# 仅 StatusBarUI 作为根场景打开时给一个最小尺寸便于预览
			# 用屏幕像素即可（根场景 eff=1）
			var w := ICONS_PER_ROW * ABSOLUTE_ICON_PX + (ICONS_PER_ROW - 1) * 2
			var h := ABSOLUTE_ICON_PX
			custom_minimum_size = Vector2(w, h)
	else:
		# 运行时：清空从 status_bar_ui.tscn 继承的 debug_statuses
		# （.tscn 中保存的调试数据是给编辑器预览用的，不应渗透到实例化场景）
		debug_statuses = []
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_process(false)  # 运行时不需要心跳刷新
	_refresh()


func _process(_delta: float) -> void:
	# 编辑器心跳：检测 debug_statuses / 尺寸常量变化，有变化才刷新
	if not Engine.is_editor_hint():
		return
	var sig := _debug_signature()
	if sig != _last_debug_sig:
		_last_debug_sig = sig
		_refresh()


## 由 debug_statuses + 尺寸常量构造签名串，用于检测变更
func _debug_signature() -> String:
	var s := ""
	s += "icon=" + str(ABSOLUTE_ICON_PX) + "|"
	s += "font=" + str(ABSOLUTE_FONT_PX) + "|"
	s += "row=" + str(ICONS_PER_ROW) + "|"
	for e in debug_statuses:
		if e:
			s += e.status_id + ":" + str(e.stacks) + "|"
	return s


## 设置目标节点（自动查找其 StatusComponent + BlockComponent）
func setup(target: Node) -> void:
	_target = target
	call_deferred("_connect_components")


func _connect_components() -> void:
	if _target == null:
		return
	# StatusComponent
	var sc := _target.get_node_or_null("StatusComponent")
	if sc:
		sc.statuses_changed.connect(_refresh)
	# BlockComponent（护甲不是状态系统，单独监听）
	var bc := _target.get_node_or_null("BlockComponent")
	if bc and bc.has_signal("block_changed"):
		bc.block_changed.connect(_on_block_changed)
	_refresh()


func _on_block_changed(_v: int) -> void:
	_refresh()


func _refresh() -> void:
	# 清理已有子节点
	# 编辑器中用 free() 即时清理
	# 运行时用 queue_free() 让 Godot 在帧末安全释放
	var in_editor := Engine.is_editor_hint()
	for child in get_children():
		if in_editor:
			child.free()
		else:
			child.queue_free()

	# 收集要显示的项目
	var items: Array = []
	if _target != null:
		# 运行时：从 StatusComponent / BlockComponent 读取真实数据
		# 1. 护甲（虚拟状态，第一位）
		var bc := _target.get_node_or_null("BlockComponent")
		if bc and bc.has_method("has_block") and bc.has_block():
			items.append({"id": "block", "stacks": int(bc.get("current_block")), "status": null})
		# 2. 真实状态
		var sc := _target.get_node_or_null("StatusComponent")
		if sc and sc.has_method("get_statuses"):
			for st in sc.get_statuses():
				items.append({"id": st.data.id, "stacks": st.current_stacks, "status": st})
	else:
		# 编辑器 / 未 setup：用 debug_statuses 渲染
		for entry in debug_statuses:
			if entry != null:
				items.append({"id": entry.status_id, "stacks": entry.stacks, "status": null})

	# 添加图标 — GridContainer 自动按 columns 换行
	# 不再有数量截断，所有项目都会显示
	for item in items:
		_add_icon(str(item.get("id", "")), int(item.get("stacks", 0)), item.get("status"))


## 累计缩放（从根到自身）
func _get_eff_scale() -> float:
	var s := 1.0
	var node: Node = self
	while node != null:
		if node is CanvasItem:
			s *= (node as CanvasItem).scale.x
		node = node.get_parent()
	return s if s > 0 else 1.0


func _add_icon(status_id: String, stacks: int, status = null) -> void:
	var icon_path: String = status_icon_map.get(status_id, "")
	# 弱点击破 / 抗力 / 免疫 共 30 种，暂无独立美术：先用同类通用图标占位
	if icon_path.is_empty():
		if status_id.begins_with("weakness_"):
			icon_path = "res://Art/Status/vulnerable.png"
		elif status_id.begins_with("resistance_"):
			icon_path = "res://Art/Status/avalon_protection.png"
		elif status_id.begins_with("immunity_"):
			icon_path = "res://Art/Status/divine_shield.png"
	if icon_path.is_empty():
		return
	var tex = load(icon_path)
	if tex == null:
		return

	var eff := _get_eff_scale()
	var ipx := ABSOLUTE_ICON_PX / eff
	var fpx := maxi(8, int(ABSOLUTE_FONT_PX / eff))

	# 包装容器 — 图标+文字作为一个整体，占据 GridContainer 的一个单元格
	var cell := Control.new()
	cell.custom_minimum_size = Vector2(ipx, ipx)
	cell.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(cell)
	# P1 详情：悬停状态图标显示层数/剩余回合/伤害类型/规则
	if not Engine.is_editor_hint():
		var target := _target
		var status_ref = status
		DETAIL_HOVER.attach(cell, func(): return STATUS_DETAIL.build(target, status_id, status_ref, stacks))

	# 图标（TextureRect，铺满 cell）
	var tex_rect := TextureRect.new()
	tex_rect.texture = tex
	tex_rect.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	tex_rect.size = Vector2(ipx, ipx)
	tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(tex_rect)

	# 层数文字（贴在 cell 右下角）
	var label := Label.new()
	label.text = str(stacks)
	label.add_theme_font_size_override("font_size", fpx)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 3)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 定位到 cell 右下角
	label.position = Vector2(ipx * 0.55, ipx * 0.55)
	label.size = Vector2(ipx * 0.45, fpx * 1.2)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cell.add_child(label)
