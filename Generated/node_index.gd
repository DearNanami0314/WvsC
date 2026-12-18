# =========================================================
# AUTO-GENERATED node index - do not edit by hand
# Source: res://Data/Tarot/*/nodes/   key: id
# =========================================================
extends RefCounted

const PATHS: Dictionary = {
	"boss": "res://Data/Tarot/stage1_abyss_whispers/nodes/battle/boss.tres",
	"death_1_battle": "res://Data/Tarot/hidden/nodes/battle/death_1_battle.tres",
	"death_elite": "res://Data/Tarot/stage1_abyss_whispers/nodes/battle/death_elite.tres",
	"devil_miniboss": "res://Data/Tarot/stage1_abyss_whispers/nodes/battle/devil_miniboss.tres",
	"emperor_buff": "res://Data/Tarot/stage1_abyss_whispers/nodes/narrative/emperor_buff.tres",
	"empress_reward": "res://Data/Tarot/stage1_abyss_whispers/nodes/narrative/empress_reward.tres",
	"fool_event": "res://Data/Tarot/stage1_abyss_whispers/nodes/choice/fool_event.tres",
	"hermit_shop": "res://Data/Tarot/stage1_abyss_whispers/nodes/shop/hermit_shop.tres",
	"hierophant_blessing": "res://Data/Tarot/stage1_abyss_whispers/nodes/choice/hierophant_blessing.tres",
	"justice_event": "res://Data/Tarot/stage1_abyss_whispers/nodes/choice/justice_event.tres",
	"lovers_event": "res://Data/Tarot/stage1_abyss_whispers/nodes/choice/lovers_event.tres",
	"moon_mist": "res://Data/Tarot/stage1_abyss_whispers/nodes/choice/moon_mist.tres",
	"priestess_1_event": "res://Data/Tarot/hidden/nodes/narrative/priestess_1_event.tres",
	"priestess_battle": "res://Data/Tarot/stage1_abyss_whispers/nodes/battle/priestess_battle.tres",
	"prologue": "res://Data/Tarot/stage1_abyss_whispers/nodes/narrative/prologue.tres",
	"settlement": "res://Data/Tarot/stage1_abyss_whispers/nodes/settlement/settlement.tres",
	"star_puzzle": "res://Data/Tarot/stage1_abyss_whispers/nodes/narrative/star_puzzle.tres",
	"strength_buff": "res://Data/Tarot/stage1_abyss_whispers/nodes/narrative/strength_buff.tres",
	"sun_jackpot": "res://Data/Tarot/stage1_abyss_whispers/nodes/narrative/sun_jackpot.tres",
	"temperance_rest": "res://Data/Tarot/stage1_abyss_whispers/nodes/narrative/temperance_rest.tres",
	"tower_rest": "res://Data/Tarot/stage1_abyss_whispers/nodes/narrative/tower_rest.tres",
}

static func path_of(id: String) -> String:
	return str(PATHS.get(id, ""))

static func all_ids() -> Array:
	return PATHS.keys()
