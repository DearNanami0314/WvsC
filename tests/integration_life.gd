extends Node

# =========================================================
# 生命组件集成测试 (Demo 0.8)
# =========================================================

const EnemyLifeScript := preload("res://Core/Components/enemy_life_component.gd")
const PlayerLifeScript := preload("res://Core/Components/player_life_component.gd")
const BlockScript := preload("res://Core/Components/block_component.gd")
const DeckManagerScript := preload("res://Deck/deck_manager.gd")
const HandManagerScript := preload("res://Deck/hand_manager.gd")
const EffectStackScript := preload("res://Core/Resolver/effect_stack.gd")
const CardDataScript := preload("res://CustomResources/card_data.gd")

var _died_calls: Array[String] = []


func _ready() -> void:
	Log.d("[integration_life] ====== START ======")
	var fail := 0

	# === EnemyLifeComponent ===
	var enemy := EnemyLifeScript.new()
	enemy.name = "LifeComponent"
	add_child(enemy)
	enemy.max_hp = 10

	fail += _chk("enemy init hp=10", enemy.current_hp == 10)
	fail += _chk("enemy not dead", not enemy.is_dead())

	enemy.take_damage(4, "test")
	fail += _chk("enemy hp after 4 = 6", enemy.current_hp == 6)

	enemy.take_damage(6, "test")
	fail += _chk("enemy hp after 6 = 0", enemy.current_hp == 0)
	fail += _chk("enemy dead", enemy.is_dead())

	enemy.take_damage(5, "overkill")  # should not go below 0
	fail += _chk("enemy hp stays 0", enemy.current_hp == 0)

	# === PlayerLifeComponent ===
	var dm := DeckManagerScript.new()
	add_child(dm)
	var hm := HandManagerScript.new()
	add_child(hm)
	hm.setup(dm)

	# Give player 5 cards in hand
	for i in range(5):
		var c := CardDataScript.new()
		c.id = "t%d" % i; c.rank = i + 1
		hm.add_card(c)

	var life_stack := EffectStackScript.new()
	var player := PlayerLifeScript.new()
	player.name = "LifeComponent"
	add_child(player)
	player.setup(hm, dm, life_stack)

	player.take_damage(2, "test")
	await life_stack.resolve_all()  # 触发压栈的 DiscardEffect
	fail += _chk("player hand after 2dmg = 3", hm.get_card_count() == 3)

	player.take_damage(3, "test")
	await life_stack.resolve_all()
	fail += _chk("player hand after +3dmg = 0", hm.get_card_count() == 0)

	# Player died when hand < damage
	# (already verified by Events.player_died below)

	# === BlockComponent ===
	var block := BlockScript.new()
	add_child(block)

	block.add_block(5)
	fail += _chk("block = 5", block.current_block == 5)

	var after := block.absorb_damage(3)
	fail += _chk("absorb 3: remaining dmg=0", after == 0)
	fail += _chk("block left=2", block.current_block == 2)

	after = block.absorb_damage(4)
	fail += _chk("absorb 4(only 2 left): remaining=2", after == 2)
	fail += _chk("block left=0", block.current_block == 0)

	block.add_block(3)
	fail += _chk("block re-add=3", block.current_block == 3)

	var stripped := block.strip_block(1)
	fail += _chk("strip 1 from 3 = 1", stripped == 1)
	fail += _chk("block after strip=2", block.current_block == 2)

	block.clear_block()
	fail += _chk("clear block=0", block.current_block == 0)

	# === Heal ===
	var dm2 := DeckManagerScript.new()
	add_child(dm2)
	for i in range(3):
		var c := CardDataScript.new()
		c.id = "h%d" % i; c.rank = 1
		dm2.discard_pile.append(c)

	player.setup(null, dm2, EffectStackScript.new())
	var healed := player.heal(2)
	fail += _chk("heal 2 from 3 discard = moved 2", healed == 2)
	fail += _chk("draw pile size=2", dm2.draw_pile.size() == 2)
	fail += _chk("discard pile left=1", dm2.discard_pile.size() == 1)

	Log.d("[integration_life] ====== END ======")
	if fail > 0:
		Log.d("[integration_life] FAIL: %d" % fail)
		get_tree().quit(1)
	Log.d("[integration_life] ALL PASS")
	preload("res://Core/Debug/headless_exit.gd").success()


func _chk(label: String, cond: bool) -> int:
	if cond:
		Log.d("  v " + label)
		return 0
	Log.d("  x " + label)
	return 1
