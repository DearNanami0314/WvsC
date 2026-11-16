class_name MainMenu
extends Control

# =========================================================
# 主菜单 (Demo 1.2)
# 职责：
#   - 显示游戏入口界面（背景图 + 新游戏/加载游戏按钮）
#   - 新游戏 → 显示剧本选择面板 → 选择剧本后启动周目
#   - 加载游戏 → RunManager.load_saved_run()
#
# 流程：
#   新游戏 → 显示 CampaignPanel → 选剧本 → RunManager.start_new_demo_run(campaign)
#   加载游戏 → RunManager.load_saved_run()
# =========================================================

const MAIN_MENU_BG := preload("res://Art/UI/menu.png")

## 可选剧本列表（由 addons/csv_tres 自动生成注册表）
const _CAMPAIGN_REGISTRY := preload("res://Generated/campaign_registry.gd")

@onready var bg_texture: TextureRect = $Background
@onready var new_game_button: Button = $MenuPanel/NewGameButton
@onready var load_game_button: Button = $MenuPanel/LoadGameButton
@onready var window_mode_button: Button = $MenuPanel/WindowModeButton
@onready var campaign_panel: VBoxContainer = $CampaignPanel
@onready var campaign_list: VBoxContainer = $CampaignPanel/CampaignList
@onready var back_button: Button = $CampaignPanel/BackButton
@onready var seed_input: LineEdit = $CampaignPanel/SeedRow/SeedInput
@onready var random_seed_button: Button = $CampaignPanel/SeedRow/RandomSeedButton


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
	window_mode_button.pressed.connect(_on_window_mode_pressed)
	back_button.pressed.connect(_on_back_pressed)
	random_seed_button.pressed.connect(_on_random_seed_pressed)

	DisplayMode.window_mode_changed.connect(_on_window_mode_changed)
	_update_window_mode_button()

	# 构建剧本选择按钮
	_build_campaign_buttons()


## 构建剧本选择按钮
func _build_campaign_buttons() -> void:
	for campaign in _CAMPAIGN_REGISTRY.all_values():
		if campaign == null:
			continue
		var btn := Button.new()
		btn.text = campaign.display_name
		btn.custom_minimum_size = Vector2(320, 56)
		btn.pressed.connect(_on_campaign_selected.bind(campaign))
		campaign_list.add_child(btn)


## 全屏 / 窗口化
func _on_window_mode_pressed() -> void:
	DisplayMode.toggle_window_mode()


func _on_window_mode_changed(_is_fullscreen: bool) -> void:
	_update_window_mode_button()


func _update_window_mode_button() -> void:
	window_mode_button.text = "窗口化（F11）" if DisplayMode.is_fullscreen() else "全屏（F11）"


## 新游戏：显示剧本选择面板
func _on_new_game_pressed() -> void:
	$MenuPanel.visible = false
	campaign_panel.visible = true


## 返回主菜单
func _on_back_pressed() -> void:
	campaign_panel.visible = false
	$MenuPanel.visible = true


## 选中剧本：启动周目
func _on_campaign_selected(campaign: CampaignData) -> void:
	# 新游戏：如有旧存档先删除
	if SaveManager.has_save():
		SaveManager.delete_save()
	disable_buttons()
	# 读取种子输入（空 = 每局随机）
	RunManager.start_new_demo_run(campaign, seed_input.text)


## 随机种子按钮：填入一个随机种子文本
func _on_random_seed_pressed() -> void:
	seed_input.text = str(RunManager.roll_seed())


## 加载游戏
func _on_load_game_pressed() -> void:
	disable_buttons()
	if not RunManager.load_saved_run():
		load_game_button.disabled = not SaveManager.has_save()
		enable_buttons()


func disable_buttons() -> void:
	new_game_button.disabled = true
	load_game_button.disabled = true


func enable_buttons() -> void:
	new_game_button.disabled = false
	load_game_button.disabled = not SaveManager.has_save()
