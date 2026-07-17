class_name MainMenu
extends Control

# =========================================================
# 主菜单 (Demo 1.0)
# 职责：
#   - 显示游戏入口界面（背景图 + 新游戏/加载游戏按钮）
#   - 玩家选择后通过 RunManager 启动新周目或加载存档
#
# 按钮逻辑：
#   新游戏 → 删除旧存档 → RunManager.start_new_demo_run()
#   加载游戏 → RunManager.load_saved_run()（无存档则按钮禁用）
# =========================================================

const MAIN_MENU_BG := preload("res://Art/UI/menu.png")
const MAIN_MENU_SCENE := "res://Scenes/UI/main_menu.tscn"

@onready var bg_texture: TextureRect = $Background
@onready var new_game_button: Button = $MenuPanel/NewGameButton
@onready var load_game_button: Button = $MenuPanel/LoadGameButton


func _ready() -> void:
	# 设置背景
	bg_texture.texture = MAIN_MENU_BG
	bg_texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED

	# 没存档时禁用加载按钮
	load_game_button.disabled = not SaveManager.has_save()

	# 信号绑定
	new_game_button.pressed.connect(_on_new_game_pressed)
	load_game_button.pressed.connect(_on_load_game_pressed)


func _on_new_game_pressed() -> void:
	# 新游戏：如有旧存档先删除（避免新周目被旧存档污染）
	if SaveManager.has_save():
		SaveManager.delete_save()
	disable_buttons()
	RunManager.start_new_demo_run()


func _on_load_game_pressed() -> void:
	disable_buttons()
	if not RunManager.load_saved_run():
		# 加载失败：重新启用按钮并提示
		load_game_button.disabled = not SaveManager.has_save()
		enable_buttons()


func disable_buttons() -> void:
	new_game_button.disabled = true
	load_game_button.disabled = true


func enable_buttons() -> void:
	new_game_button.disabled = false
	load_game_button.disabled = not SaveManager.has_save()