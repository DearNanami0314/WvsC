class_name CsvSchema
extends RefCounted

# =========================================================
# CSV ↔ .tres 表定义（P1：怪物 / 怪物技能 / 效果子表）
# 说明：schema 用"代码字典"描述（开发者维护，非策划）；列名/类型尽可能
#       从 @export 反射自动推导，只有引用/子表等复杂字段在此显式声明。
# 字段说明：
#   id/csv           表标识与文件名
#   script/folder    目标 Resource 脚本与目录
#   key              主键列（同时决定文件名 {key}.tres）
#   registry         自动生成的注册表输出路径（""=不生成）
#   exclude          不导出到 CSV 的字段
#   refs             {字段: {mode:"ref"|"ref_list", folder, by}}
#   children         子表定义数组（见 _child_schema）
# =========================================================


## 效果别名 → 效果脚本路径（策划在 CSV 里写别名）
static func effect_alias_map() -> Dictionary:
	var base := "res://Core/Effects/"
	return {
		"damage": base + "damage_effect.gd",
		"dot": base + "dot_damage_effect.gd",
		"player_damage": base + "player_damage_effect.gd",
		"pounce": base + "pounce_effect.gd",
		"heal": base + "heal_effect.gd",
		"block": base + "block_effect.gd",
		"strip_block": base + "strip_block_effect.gd",
		"reduce_block": base + "reduce_block_effect.gd",
		"draw": base + "draw_effect.gd",
		"buff_draw": base + "buff_draw_effect.gd",
		"apply_status": base + "apply_status_effect.gd",
		"cleanse": base + "cleanse_effect.gd",
		"corruption": base + "corruption_effect.gd",
		"cycle": base + "cycle_effect.gd",
		"scry": base + "scry_effect.gd",
		"discard": base + "discard_effect.gd",
		"discard_cards": base + "discard_cards_effect.gd",
		"discard_from_draw": base + "discard_from_draw_effect.gd",
		"destroy_from_discard": base + "destroy_from_discard_effect.gd",
		"destroy_selected": base + "destroy_selected_effect.gd",
		"execute": base + "execute_effect.gd",
		"sequence": base + "sequence_effect.gd",
		"conditional": base + "conditional_effect.gd",
		"repeat_until": base + "repeat_until_effect.gd",
		"enemy_discard": base + "enemy_discard_effect.gd",
		"enemy_draw": base + "enemy_draw_effect.gd",
		"replay_last_skill": base + "replay_last_skill_effect.gd",
		"damage_lowest_enemy_chain": base + "damage_lowest_enemy_chain_effect.gd",
		"set_var": base + "set_var_effect.gd",
		"passive_bonus": base + "passive_bonus_effect.gd",
		"transform_card": base + "transform_card_effect.gd",
		"set_environment": base + "set_environment_effect.gd",
		"set_weather": base + "set_environment_effect.gd",
		"set_field": base + "set_environment_effect.gd",
		"force_death": base + "force_death_effect.gd",
		"apply_card_status": base + "apply_card_status_effect.gd",
		"cleanse_card_status": base + "cleanse_card_status_effect.gd",
		"self_damage": base + "self_damage_effect.gd",
		"adjust_time_bar": base + "adjust_time_bar_effect.gd",
		"grant_companion": base + "grant_companion_effect.gd",
		"set_flag": base + "set_flag_effect.gd",
		"extra_enemy_action": base + "extra_enemy_action_effect.gd",
		"summon_enemy": base + "summon_enemy_effect.gd",
		"heal_enemy": base + "heal_enemy_effect.gd",
		"for_each_enemy": base + "for_each_enemy_effect.gd",
		"fate_provocation": base + "fate_provocation_effect.gd",
		"maintained_link": base + "maintained_link_effect.gd",
		"evolve_enemy": base + "evolve_enemy_effect.gd",
		"force_play_random": base + "force_play_random_effect.gd",
	}


## 全部表定义（含动态的塔罗关卡表）
static func all() -> Dictionary:
	var base: Dictionary = {
		"enemies": {
			"id": "enemies",
			"csv": "enemies/enemies.csv",
			"script": "res://CustomResources/enemy_data.gd",
			"folder": "res://Data/Enemies/",
			"key": "id",
			"filename": "{key}.tres",
			"registry": "res://Generated/enemy_registry.gd",
			"exclude": [],
			"refs": {
				"skills": {"mode": "ref_list", "folder": "res://Data/EnemySkills/", "by": "id"},
				"traits": {"mode": "json"},
			},
			"children": [],
		},
		"enemy_traits": {
			"id": "enemy_traits",
			"csv": "enemy_traits/enemy_traits.csv",
			"script": "res://CustomResources/enemy_trait_data.gd",
			"folder": "res://Data/EnemyTraits/",
			"key": "id",
			"filename": "{key}.tres",
			"registry": "res://Generated/enemy_trait_registry.gd",
			"exclude": [],
			"refs": {},
			"children": [],
		},
		"companions": {
			"id": "companions",
			"csv": "companions/companions.csv",
			"script": "res://CustomResources/companion_data.gd",
			"folder": "res://Data/Companions/",
			"key": "id",
			"filename": "{key}.tres",
			"registry": "res://Generated/companion_registry.gd",
			"exclude": [],
			"refs": {},
			"children": [
				_effect_child("companions/companion_effects.csv", "companion_id", "effects"),
			],
		},
		"encyclopedia": {
			"id": "encyclopedia",
			"csv": "encyclopedia/encyclopedia.csv",
			"script": "res://CustomResources/encyclopedia_entry.gd",
			"folder": "res://Data/Encyclopedia/",
			"key": "id",
			"filename": "{key}.tres",
			"registry": "res://Generated/encyclopedia_registry.gd",
			"exclude": [],
			"refs": {},
			"children": [],
		},
		"card_statuses": {
			"id": "card_statuses",
			"csv": "card_statuses/card_statuses.csv",
			"script": "res://CustomResources/card_status_data.gd",
			"folder": "res://Data/CardStatuses/",
			"key": "id",
			"filename": "{key}.tres",
			"registry": "res://Generated/card_status_registry.gd",
			"exclude": [],
			"refs": {},
			"children": [
				{
					"csv": "card_statuses/card_status_triggers.csv", "link": "status_id", "order": "order",
					"field": "triggers",
					"script": "res://CustomResources/card_status_trigger.gd",
					"refs": {},
					"children": [
						_effect_child("card_statuses/card_status_trigger_effects.csv", "status_id", "effects", "trigger_order", _effect_branches()),
					],
				},
			],
		},
		"reward_profiles": {
			"id": "reward_profiles",
			"csv": "rewards/reward_profiles.csv",
			"script": "res://CustomResources/reward_profile_data.gd",
			"folder": "res://Data/Rewards/Profiles/",
			"key": "id",
			"filename": "{key}.tres",
			"registry": "res://Generated/reward_profile_registry.gd",
			"exclude": [],
			"refs": {},
			"children": [
				{
					"csv": "rewards/reward_entries.csv", "link": "profile_id", "order": "order",
					"field": "entries",
					"script": "res://CustomResources/reward_entry_data.gd",
					"refs": {},
					"children": [],
				},
			],
		},
		"reward_pools": {
			"id": "reward_pools",
			"csv": "rewards/reward_pools.csv",
			"script": "res://CustomResources/reward_pool_data.gd",
			"folder": "res://Data/Rewards/Pools/",
			"key": "id",
			"filename": "{key}.tres",
			"registry": "res://Generated/reward_pool_registry.gd",
			"exclude": [],
			"refs": {},
			"children": [],
		},
		"battle_buffs": {
			"id": "battle_buffs",
			"csv": "rewards/buffs.csv",
			"script": "res://CustomResources/battle_buff_data.gd",
			"folder": "res://Data/Rewards/Buffs/",
			"key": "id",
			"filename": "{key}.tres",
			"registry": "res://Generated/battle_buff_registry.gd",
			"exclude": [],
			"refs": {
				"pre_battle_statuses": {"mode": "json"},
				"modifiers": {"mode": "json"},
			},
			"children": [],
		},
		"enemy_skills": {
			"id": "enemy_skills",
			"csv": "enemy_skills/enemy_skills.csv",
			"script": "res://CustomResources/enemy_skill.gd",
			"folder": "res://Data/EnemySkills/",
			"key": "id",
			"filename": "{key}.tres",
			"registry": "res://Generated/enemy_skill_registry.gd",
			"exclude": [],
			"refs": {},
			"children": [_effect_child("enemy_skills/enemy_skill_effects.csv", "skill_id", "effects", "", _effect_branches())],
		},
		"skills": {
			"id": "skills",
			"csv": "skills/skills.csv",
			"script": "res://CustomResources/skill_data.gd",
			"folder": "res://Data/Skills/",
			"key": "id",
			"filename": "{key}.tres",
			"registry": "res://Generated/skill_registry.gd",
			"exclude": [],
			"refs": {},
			"children": [_effect_child("skills/skill_effects.csv", "skill_id", "effects", "", _effect_branches())],
		},
		"statuses": {
			"id": "statuses",
			"csv": "statuses/statuses.csv",
			"script": "res://CustomResources/status_data.gd",
			"folder": "res://Data/Statuses/",
			"key": "id",
			"filename": "{key}.tres",
			"registry": "res://Generated/status_registry.gd",
			"exclude": [],
			"refs": {},
			"children": [
				{
					"csv": "statuses/status_triggers.csv", "link": "status_id", "order": "order",
					"field": "triggers",
					"script": "res://CustomResources/status_trigger.gd",
					"refs": {},
					"children": [_effect_child("statuses/status_trigger_effects.csv", "status_id", "effects", "trigger_order")],
				},
				_effect_child("statuses/status_apply_effects.csv", "status_id", "on_apply_effects"),
				_effect_child("statuses/status_remove_effects.csv", "status_id", "on_remove_effects"),
			],
		},
		"battles": {
			"id": "battles",
			"csv": "battles/battles.csv",
			"script": "res://CustomResources/battle_config.gd",
			"folder": "res://Data/Battles/",
			"key": "battle_id",
			"filename": "{key}.tres",
			"registry": "",
			"exclude": [],
			"refs": {
				"enemies": {"mode": "ref_list", "folder": "res://Data/Enemies/", "by": "id"},
				"enemy_overrides": {"mode": "json"},
				"card_reward_pool": {"mode": "ref_list", "folder": "res://Data/Cards/", "by": "id"},
				"background_texture": {"mode": "path"},
				"initial_weather": {"mode": "ref", "folder": "res://Data/Environments/", "by": "id"},
				"initial_field": {"mode": "ref", "folder": "res://Data/Environments/", "by": "id"},
			},
			"children": [],
		},
		"cards": {
			"id": "cards",
			"csv": "cards/cards.csv",
			"script": "res://CustomResources/card_data.gd",
			"folder": "res://Data/Cards/",
			"key": "id",
			"filename": "{key}.tres",
			"registry": "res://Generated/card_registry.gd",
			"exclude": [],
			"refs": {
				"art": {"mode": "path"},
			},
			"children": [
				{
					"csv": "cards/card_special.csv", "link": "card_id", "order": "order",
					"field": "special", "single": true,
					"script": "res://Core/Cards/card_special_data.gd",
					"refs": {},
					"children": [
						{
							"csv": "cards/card_special_effects.csv", "link": "card_id", "order": "order",
							"slot_col": "slot",
							"slot_fields": {
								"hold": "hold_sequence",
								"trigger": "trigger_sequence",
								"active": "active_sequence",
							},
							"branch_map": _effect_branches(),
							"wrap_script": "res://Core/Cards/effect_sequence.gd",
							"alias_col": "effect",
							"alias_map": effect_alias_map(),
							"value_cols": ["amount", "stacks", "damage_type"],
							"ref_cols": {"status": {"folder": "res://Data/Statuses/", "param": "status_data"}},
							"json_col": "extra_params",
						},
					],
				},
			],
		},
		"campaigns": {
			"id": "campaigns",
			"csv": "campaigns/campaigns.csv",
			"script": "res://CustomResources/campaign_data.gd",
			"folder": "res://Data/Campaigns/",
			"key": "campaign_id",
			"filename": "{key}.tres",
			"registry": "res://Generated/campaign_registry.gd",
			"exclude": [],
			"refs": {
				"character_data": {"mode": "ref", "folder": "res://Data/", "by": "id"},
			},
			"children": [
				{
					"csv": "campaigns/campaign_stages.csv", "link": "campaign_id", "order": "order",
					"field": "stages", "dict": true,
					"columns": ["stage_id", "display_name", "deck_path", "description"],
				},
			],
		},
		"characters": {
			"id": "characters",
			"csv": "characters/characters.csv",
			"script": "res://CustomResources/character_data.gd",
			"folder": "res://Data/",
			"key": "id",
			"filename": "{key}.tres",
			"registry": "",
			"exclude": [],
			"refs": {
				"big_joker": {"mode": "ref", "folder": "res://Data/Cards/", "by": "id"},
				"little_joker": {"mode": "ref", "folder": "res://Data/Cards/", "by": "id"},
				"starting_deck": {"mode": "ref_list", "folder": "res://Data/Cards/", "by": "id"},
			},
			"children": [
				{
					"csv": "characters/character_skills.csv", "link": "character_id", "order": "order",
					"field": "skill_slots",
					"script": "res://CustomResources/character_skill_slot.gd",
					"refs": {"skill": {"mode": "ref", "folder": "res://Data/Skills/", "by": "id"}},
					"children": [],
				},
			],
		},
		"shops": {
			"id": "shops",
			"csv": "shops/shops.csv",
			"script": "res://CustomResources/shop_data.gd",
			"folder": "res://Data/Shops/",
			"key": "id",
			"filename": "{key}.tres",
			"registry": "res://Generated/shop_registry.gd",
			"exclude": [],
			"refs": {},
			"children": [],
		},
		"environments": {
			"id": "environments",
			"csv": "environments/environments.csv",
			"script": "res://CustomResources/environment_data.gd",
			"folder": "res://Data/Environments/",
			"key": "id",
			"filename": "{key}.tres",
			"registry": "res://Generated/environment_registry.gd",
			"exclude": [],
			"refs": {
				"icon": {"mode": "path"},
				"modifiers": {"mode": "json"},
			},
			"children": [
				{
					"csv": "environments/environment_triggers.csv", "link": "environment_id", "order": "order",
					"field": "triggers",
					"script": "res://CustomResources/environment_trigger.gd",
					"refs": {},
					"children": [
						_effect_child(
							"environments/environment_trigger_effects.csv",
							"environment_id", "effects", "trigger_order", _effect_branches()
						),
					],
				},
			],
		},
		# 共享隐藏塔罗牌（各关之外，独立事件；由效果按需插入，可重复使用）
		"tarot_hidden": {
			"id": "tarot_hidden",
			"csv": "tarot/hidden/cards.csv",
			"script": "res://CustomResources/tarot_card.gd",
			"folder": "res://Data/Tarot/hidden/cards/",
			"key": "card_id",
			"filename": "{key}.tres",
			"registry": "res://Generated/tarot_hidden_registry.gd",
			"exclude": ["on_reveal_effect", "on_reveal_manipulations"],
			"refs": {
				"art_texture": {"mode": "path"},
				"back_texture": {"mode": "path"},
				"reward_profile": {"mode": "ref", "folder": "res://Data/Rewards/Profiles/", "by": "id"},
			},
			"children": [
				{
					"csv": "tarot/hidden/card_effect.csv", "link": "card_id", "order": "order",
					"field": "tarot_effect", "single": true,
					"script": "res://CustomResources/tarot_effect_config.gd",
					"refs": {"params": {"mode": "json"}},
					"children": [],
				},
			],
		},
	}
	base.merge(stage_schemas())
	return base


## 动态：塔罗按"一幕一套"——扫描 res://Data/Tarot/<stage>/ 逐关生成 schema
## （卡牌是扁平记录；节点是图结构，按 id 引用、不做成表）
static func stage_schemas() -> Dictionary:
	var out := {}
	var root := DirAccess.open("res://Data/Tarot/")
	if root == null:
		return out
	root.list_dir_begin()
	var d := root.get_next()
	while d != "":
		if root.current_is_dir() and not d.begins_with(".") and d != "hidden":
			var cards_dir := "res://Data/Tarot/%s/cards/" % d
			if DirAccess.dir_exists_absolute(cards_dir):
				var tid := "tarot_" + d
				out[tid] = {
					"id": tid,
					"csv": "tarot/%s/cards.csv" % d,
					"script": "res://CustomResources/tarot_card.gd",
					"folder": cards_dir,
					"key": "card_id",
					"filename": "{key}.tres",
					"registry": "",
					"exclude": ["on_reveal_effect", "on_reveal_manipulations"],
					"refs": {
						"art_texture": {"mode": "path"},
						"back_texture": {"mode": "path"},
						"reward_profile": {"mode": "ref", "folder": "res://Data/Rewards/Profiles/", "by": "id"},
					},
					"children": [
						{
							"csv": "tarot/%s/card_effect.csv" % d, "link": "card_id", "order": "order",
							"field": "tarot_effect", "single": true,
							"script": "res://CustomResources/tarot_effect_config.gd",
							"refs": {"params": {"mode": "json"}},
							"children": [],
						},
					],
				}
				# 牌堆本体（deck.tres）：卡片组成 + 顺序约束 + 隐藏牌池 + 关末效果
				out["tarot_%s_deck" % d] = {
					"id": "tarot_%s_deck" % d,
					"csv": "tarot/%s/deck.csv" % d,
					"script": "res://CustomResources/tarot_deck.gd",
					"folder": "res://Data/Tarot/%s/" % d,
					"key": "deck_id",
					"filename": "deck.tres",
					"registry": "",
					"exclude": ["_removed_hidden"],
					"refs": {
						"cards": {"mode": "ref_list", "folder": cards_dir, "by": "card_id"},
						"hidden_cards": {"mode": "ref_list", "folder": cards_dir, "by": "card_id"},
					},
					"children": [
						{
							"csv": "tarot/%s/deck_constraints.csv" % d, "link": "deck_id", "order": "order",
							"field": "order_constraints", "dict": true,
							"columns": ["before", "after"],
						},
						{
							"csv": "tarot/%s/deck_effect.csv" % d, "link": "deck_id", "order": "order",
							"field": "stage_complete_effect", "single": true,
							"script": "res://CustomResources/stat_effect.gd",
							"refs": {
								"add_cards": {"mode": "ref_list", "folder": "res://Data/Cards/", "by": "id"},
								"add_modifiers": {"mode": "json"},
								"add_pre_battle_statuses": {"mode": "json"},
								"set_weather": {"mode": "ref", "folder": "res://Data/Environments/", "by": "id"},
								"set_field": {"mode": "ref", "folder": "res://Data/Environments/", "by": "id"},
							},
							"children": [],
						},
					],
				}
		d = root.get_next()
	root.list_dir_end()
	return out


## 控制流效果的分支映射：别名 → {分支名: params 键}
## 子表会多出 parent / slot 两列，用 parent(父效果 order) + slot(分支名) 表达嵌套
static func _effect_branches() -> Dictionary:
	return {
		"conditional": {"if_true": "if_true_effects", "if_false": "if_false_effects"},
		"sequence": {"seq": "effects"},
		"repeat_until": {"body": "repeat_effects"},
		"for_each_enemy": {"body": "body_effects"},
	}


## 效果列表子表（alias + 参数列 + 引用列 + JSON 兜底）
static func _effect_child(csv: String, link: String, field: String, link2: String = "", branch_map: Dictionary = {}) -> Dictionary:
	var ch := {
		"csv": csv, "link": link, "order": "order", "field": field,
		"alias_col": "effect", "alias_map": effect_alias_map(),
		"value_cols": ["amount", "stacks", "damage_type"],
		"ref_cols": {"status": {"folder": "res://Data/Statuses/", "param": "status_data"}},
		"json_col": "extra_params",
	}
	if not link2.is_empty():
		ch["link2"] = link2
	if not branch_map.is_empty():
		ch["branch_map"] = branch_map
	return ch


## 取某张表定义（不存在返回空字典）
static func get_schema(table_id: String) -> Dictionary:
	return all().get(table_id, {})


## 参数级校验（导入期）：返回 "" 表示通过，否则为错误文案
## 目前只校验效果参数里的 condition；新增校验在此扩展即可
static func validate_param(param_name: String, value: String) -> String:
	match param_name:
		"condition", "stop_condition":
			var r: Dictionary = ConditionEvaluator.validate(value)
			if bool(r.get("ok", true)):
				return ""
			return str(r.get("error", "条件表达式无效"))
		_:
			return ""


## 需要自动生成注册表的目录（folder/key/out）
## 消费方 preload(out_path).ENTRIES 得到 {id: Resource}
static func registry_specs() -> Array:
	return [
		{"folder": "res://Data/Enemies/", "key": "id", "out": "res://Generated/enemy_registry.gd"},
		{"folder": "res://Data/EnemyTraits/", "key": "id", "out": "res://Generated/enemy_trait_registry.gd"},
		{"folder": "res://Data/Companions/", "key": "id", "out": "res://Generated/companion_registry.gd"},
		{"folder": "res://Data/Encyclopedia/", "key": "id", "out": "res://Generated/encyclopedia_registry.gd"},
		{"folder": "res://Data/CardStatuses/", "key": "id", "out": "res://Generated/card_status_registry.gd"},
		{"folder": "res://Data/Rewards/Profiles/", "key": "id", "out": "res://Generated/reward_profile_registry.gd"},
		{"folder": "res://Data/Rewards/Pools/", "key": "id", "out": "res://Generated/reward_pool_registry.gd"},
		{"folder": "res://Data/Rewards/Buffs/", "key": "id", "out": "res://Generated/battle_buff_registry.gd"},
		{"folder": "res://Data/EnemySkills/", "key": "id", "out": "res://Generated/enemy_skill_registry.gd"},
		{"folder": "res://Data/Skills/", "key": "id", "out": "res://Generated/skill_registry.gd"},
		{"folder": "res://Data/Statuses/", "key": "id", "out": "res://Generated/status_registry.gd"},
		{"folder": "res://Data/Cards/", "key": "id", "out": "res://Generated/card_registry.gd"},
		{"folder": "res://Data/Shops/", "key": "id", "out": "res://Generated/shop_registry.gd"},
		{"folder": "res://Data/Environments/", "key": "id", "out": "res://Generated/environment_registry.gd"},
		{"folder": "res://Data/Campaigns/", "key": "campaign_id", "out": "res://Generated/campaign_registry.gd"},
		# 共享隐藏塔罗牌（各关之外）
		{"folder": "res://Data/Tarot/hidden/cards/", "key": "card_id", "out": "res://Generated/tarot_hidden_registry.gd"},
	]


# =========================================================
# 反射：脚本的 @export 字段信息
# =========================================================

## 返回 [{name, type, hint, hint_string, usage}]（只含脚本 @export 变量）
static func exports_of(script_path: String) -> Array:
	var out: Array = []
	var script: Script = load(script_path)
	if script == null:
		push_error("[CsvSchema] 无法加载脚本: %s" % script_path)
		return out
	var inst: Object = script.new()
	if inst == null:
		return out
	for p in inst.get_property_list():
		var usage: int = int(p.get("usage", 0))
		if not (usage & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		if usage & PROPERTY_USAGE_CATEGORY:
			continue
		if usage & PROPERTY_USAGE_GROUP:
			continue
		out.append({
			"name": str(p.get("name", "")),
			"type": int(p.get("type", TYPE_NIL)),
			"hint": int(p.get("hint", PROPERTY_HINT_NONE)),
			"hint_string": str(p.get("hint_string", "")),
			"usage": usage,
		})
	if inst is RefCounted:
		pass  # 交给引用计数释放
	return out


## 主表 CSV 列顺序：key + 所有 @export（排除 exclude / 引用列 / 子表列）
static func main_columns(schema: Dictionary) -> Array:
	var cols: Array = [str(schema.get("key", "id"))]
	var exclude: Array = schema.get("exclude", [])
	var refs: Dictionary = schema.get("refs", {})
	var child_fields: Array = []
	for ch in schema.get("children", []):
		child_fields.append(str(ch.get("field", "")))
	for p in exports_of(str(schema.get("script", ""))):
		var name: String = p["name"]
		if name == schema.get("key", "id"):
			continue
		if name in exclude:
			continue
		if child_fields.has(name):
			continue
		cols.append(name)
	# 追加引用列（放在最后）
	for f in refs.keys():
		if not cols.has(f):
			cols.append(str(f))
	return cols
