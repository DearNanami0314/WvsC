class_name PatternHintUI
extends Label

# =========================================================
# 牌型提示 UI
# 职责：显示当前选牌组成的牌型
#       操作不合法时临时在该位置显示错误提示，随后恢复牌型文本
# =========================================================

const ERROR_DURATION := 2.0
const ERROR_COLOR := Color(1.0, 0.45, 0.4, 1.0)
const NORMAL_COLOR := Color(1.0, 1.0, 1.0, 1.0)

var _last_text := "当前牌型：无效牌型"
var _error_tween: Tween = null


func _ready() -> void:
	text = _last_text
	Events.pattern_updated.connect(_on_pattern_updated)
	Events.pattern_error_requested.connect(_on_pattern_error_requested)


func _on_pattern_updated(_pattern_type: int, pattern_text: String) -> void:
	_last_text = "当前牌型：%s" % pattern_text
	_clear_error()
	text = _last_text


func _on_pattern_error_requested(message: String) -> void:
	if _error_tween != null:
		_error_tween.kill()
	text = message
	modulate = ERROR_COLOR
	_error_tween = create_tween()
	_error_tween.tween_interval(ERROR_DURATION)
	_error_tween.tween_callback(_restore_text)


func _restore_text() -> void:
	text = _last_text
	modulate = NORMAL_COLOR
	_error_tween = null


func _clear_error() -> void:
	if _error_tween != null:
		_error_tween.kill()
		_error_tween = null
	modulate = NORMAL_COLOR
