class_name EnvironmentHUD
extends CanvasLayer

const DETAIL_HOVER := preload("res://Core/Details/detail_hover.gd")
const ENV_DETAIL := preload("res://Core/Details/builders/environment_detail_builder.gd")

# =========================================================
# 天气 / 场地 HUD (Demo 1.7.3)
# 顶部中央显示当前天气与场地、剩余轮数
# =========================================================

@onready var root: Control = $Root
@onready var weather_label: Label = %WeatherLabel
@onready var field_label: Label = %FieldLabel


func _ready() -> void:
	layer = 9
	Events.environment_changed.connect(_on_environment_changed)
	_refresh()
	DETAIL_HOVER.attach(weather_label, func(): return ENV_DETAIL.build_active(EnvironmentData.Kind.WEATHER))
	DETAIL_HOVER.attach(field_label, func(): return ENV_DETAIL.build_active(EnvironmentData.Kind.FIELD))


func _on_environment_changed(_weather_id: String, _weather_remaining: int,
		_field_id: String, _field_remaining: int) -> void:
	_refresh()


func _refresh() -> void:
	var rs = RunManager.run_state
	if rs == null or rs.environment_state == null:
		root.visible = false
		return
	root.visible = true
	var st = rs.environment_state
	weather_label.text = _line("天气", st, EnvironmentData.Kind.WEATHER)
	field_label.text = _line("场地", st, EnvironmentData.Kind.FIELD)


func _line(prefix: String, st, kind: int) -> String:
	var id: String = str(st.active_id(kind))
	var data := EnvironmentLibrary.get_entry(id)
	var name: String = data.display_name if data != null else id
	var remaining: int = int(st.remaining(kind))
	var tail: String = "常态" if remaining < 0 else "剩余 %d 轮" % remaining
	return "%s：%s（%s）" % [prefix, name, tail]
