extends SceneTree

const NODE_INDEX := preload("res://Core/Run/node_index.gd")

func _init():
	print("=== .tres Load Test ===")
	# Test loading CampaignData
	var campaign = load("res://Data/Campaigns/gate_of_boundary.tres")
	if campaign == null:
		print("FAIL: CampaignData load failed")
		quit(1)
		return
	print("PASS: CampaignData loaded: %s" % campaign.display_name)
	print("  stages count: %d" % campaign.stages.size())
	
	# Test loading TarotDeck
	var deck = load("res://Data/Tarot/stage1_abyss_whispers/deck.tres")
	if deck == null:
		print("FAIL: TarotDeck load failed")
		quit(1)
		return
	print("PASS: TarotDeck loaded: %s" % deck.display_name)
	print("  cards count: %d" % deck.cards.size())
	print("  hidden_cards count: %d" % deck.hidden_cards.size())
	
	# Check first card (Magician)
	var card = deck.cards[0]
	if card == null:
		print("FAIL: first card is null")
		quit(1)
		return
	print("PASS: first card: %s (arcana=%d, is_start=%s)" % [card.display_name, card.major_arcana_index, card.is_stage_start])
	print("  entry_node_id: %s" % card.entry_node_id)
	
	# Check entry node via global index
	var node = NODE_INDEX.load_node(card.entry_node_id)
	if node == null:
		print("FAIL: entry node is null: %s" % card.entry_node_id)
		quit(1)
		return
	print("PASS: entry node: id=%s, display_name=%s" % [node.id, node.display_name])
	
	# Check last card (World)
	var last_card = deck.cards[deck.cards.size() - 1]
	if last_card == null:
		print("FAIL: last card is null")
		quit(1)
		return
	print("PASS: last card: %s (is_end=%s)" % [last_card.display_name, last_card.is_stage_end])
	
	# Check hidden card（该 deck 可能没有 hidden_cards）
	if deck.hidden_cards.is_empty():
		print("SKIP: hidden_cards 为空")
	else:
		var hidden = deck.hidden_cards[0]
		if hidden == null:
			print("FAIL: first hidden card is null")
			quit(1)
			return
		print("PASS: first hidden card: %s" % hidden.display_name)
	
	# Check chariot effect (Demo 1.4: 战车转为效果牌)
	var chariot = null
	for c in deck.cards:
		if c.card_id == "stage1_chariot":
			chariot = c
			break
	if chariot == null:
		print("FAIL: chariot card not found")
		quit(1)
		return
	if not chariot.is_effect_card() or chariot.tarot_effect == null:
		print("FAIL: chariot 应为效果牌")
		quit(1)
		return
	print("PASS: chariot 效果牌: %s" % chariot.tarot_effect.effect_type)
	
	print("=== ALL PASS ===")
	preload("res://Core/Debug/headless_exit.gd").success()
