extends Node

# =========================================================
# Demo 1.7 P2 技能槽位 / 草案技能回归测试
# 覆盖：
#   - CharacterStats.skill_slots 是唯一事实来源
#   - set_skill_slot / replace_skill / remove_skill
#   - 存档保存 {slot: skill_id}，读档恢复
#   - 旧存档只有 skills 数组时按槽位顺序回填
#   - SkillResolver 能立刻读到新槽位
#   - 10 个草案技能结构与条件
# =========================================================

const SkillLibraryScript := preload("res://Core/Skills/skill_registry.gd")

var _failures := 0


func _ready() -> void:
	Log.d("[test_skill_slots] ====== START ======")
	_failures = 0

	var merlin: CharacterData = load("res://Data/merlin.tres") as CharacterData
	_assert_true("merlin 可加载", merlin != null)
	if merlin == null:
		_finish()
		return

	var cs := CharacterStats.new()
	cs.init_from_data(merlin)
	_assert_eq("初始槽位数量", str(cs.skill_slots.size()), "10")
	_assert_true("PAIR 初始为元素调和", cs.skill_slots.get("PAIR") == SkillLibraryScript.get_skill_by_id("merlin_pair_heal"))

	# ---------- 1. set_skill_slot ----------
	var swift = SkillLibraryScript.get_skill_by_id("swift_strike")
	_assert_true("迅击可加载", swift != null)
	_assert_true("set_skill_slot 返回 true", cs.set_skill_slot("PAIR", swift))
	_assert_true("PAIR 已替换", cs.skill_slots.get("PAIR") == swift)
	_assert_true("skills 含迅击", cs.skills.has(swift))
	_assert_true("skills 不含元素调和", not cs.skills.has(SkillLibraryScript.get_skill_by_id("merlin_pair_heal")))

	# SkillResolver 立即生效
	var resolver := SkillResolver.new()
	resolver.configure(cs.skill_slots)
	_assert_true("PAIR 解析到迅击", resolver.get_skill_for_pattern(PatternTypes.Type.PAIR) == swift)

	# ---------- 2. 存档 / 读档 ----------
	var saved: Dictionary = cs.export_save()
	_assert_eq("存档 skill_slots.PAIR", str(saved.get("skill_slots", {}).get("PAIR", "")), "swift_strike")

	var cs2 := CharacterStats.new()
	cs2.init_from_data(merlin)
	cs2.load_from_save(saved)
	_assert_true("读档 PAIR = 迅击", cs2.skill_slots.get("PAIR") == swift)
	_assert_true("读档 FLUSH 保持元素护盾",
		cs2.skill_slots.get("FLUSH") == SkillLibraryScript.get_skill_by_id("merlin_flush_shield"))

	# ---------- 3. 旧存档（只有 skills 数组）----------
	var old_save: Dictionary = saved.duplicate(true)
	old_save.erase("skill_slots")
	old_save["skills"] = [{"id": "venom_lance"}]
	var cs3 := CharacterStats.new()
	cs3.init_from_data(merlin)
	cs3.load_from_save(old_save)
	_assert_true("旧存档按槽位顺序回填 PAIR",
		cs3.skill_slots.get("PAIR") == SkillLibraryScript.get_skill_by_id("venom_lance"))

	# ---------- 4. replace_skill / remove_skill ----------
	var pierce = SkillLibraryScript.get_skill_by_id("pierce")
	var flush_old = cs2.skill_slots.get("FLUSH")
	cs2.replace_skill(flush_old, pierce)
	_assert_true("replace_skill 更新 FLUSH", cs2.skill_slots.get("FLUSH") == pierce)
	cs2.remove_skill(pierce)
	_assert_true("remove_skill 清空 FLUSH", not cs2.skill_slots.has("FLUSH"))
	_assert_true("skills 不含穿刺", not cs2.skills.has(pierce))

	# ---------- 5. 10 个草案技能 ----------
	var draft_ids := [
		"swift_strike", "bulwark", "venom_lance", "focus_draw", "pierce",
		"battle_trance", "purge", "overkill", "last_stand", "suit_combo",
	]
	for id in draft_ids:
		var s = SkillLibraryScript.get_skill_by_id(str(id))
		_assert_true("草案技能存在 %s" % id, s != null)
		if s != null:
			_assert_true("%s 有 effects" % id, s.effects.size() > 0)

	# 关键结构
	var last_stand = SkillLibraryScript.get_skill_by_id("last_stand")
	if last_stand != null and last_stand.effects.size() > 0:
		var cond = last_stand.effects[0]
		_assert_true("背水一战使用条件",
			str(cond.effect_script_path).ends_with("conditional_effect.gd"))
		_assert_true("背水一战条件含本回合受伤",
			str(cond.params.get("condition", "")).contains("info.damage_taken_this_turn"))

	var purge = SkillLibraryScript.get_skill_by_id("purge")
	if purge != null and purge.effects.size() > 0:
		_assert_true("净化首效果是 cleanse",
			str(purge.effects[0].effect_script_path).ends_with("cleanse_effect.gd"))
		_assert_eq("净化 filter_mode", str(purge.effects[0].params.get("filter_mode", "")), "negative")

	var overkill = SkillLibraryScript.get_skill_by_id("overkill")
	if overkill != null and overkill.effects.size() >= 2:
		_assert_true("过量击杀第二效果是 conditional",
			str(overkill.effects[1].effect_script_path).ends_with("conditional_effect.gd"))
		_assert_eq("过量击杀条件", str(overkill.effects[1].params.get("condition", "")), "target_dead")

	var suit_combo = SkillLibraryScript.get_skill_by_id("suit_combo")
	if suit_combo != null and suit_combo.effects.size() > 0:
		_assert_true("同花连击条件含 q.played_suit",
			str(suit_combo.effects[0].params.get("condition", "")).contains("q.played_suit"))

	# ---------- 6. 控制台 LearnSkill ----------
	await _test_console_learn()

	_finish()


func _test_console_learn() -> void:
	var scene = load("res://Battle/battle.tscn")
	_assert_true("battle.tscn 可加载", scene != null)
	if scene == null:
		return
	var battle = scene.instantiate()
	add_child(battle)
	await get_tree().process_frame
	await get_tree().process_frame

	var result: String = CommandProcessor.execute("LearnSkill PAIR swift_strike", battle)
	Log.d("[test_skill_slots] LearnSkill result: %s" % result)
	_assert_true("控制台 LearnSkill 成功", result.contains("已学习"))
	var swift = SkillLibraryScript.get_skill_by_id("swift_strike")
	_assert_true("控制台更新 PAIR", battle.character_stats.skill_slots.get("PAIR") == swift)


func _finish() -> void:
	Log.d("[test_skill_slots] ====== END ======")
	if _failures > 0:
		Log.d("[test_skill_slots] FAIL: %d cases" % _failures)
		get_tree().quit(1)
	else:
		Log.d("[test_skill_slots] ALL PASS")
		preload("res://Core/Debug/headless_exit.gd").success()


func _assert_eq(label: String, actual: Variant, expected: Variant) -> void:
	if str(actual) == str(expected):
		Log.d("  PASS %s" % label)
		return
	_failures += 1
	Log.d("  FAIL %s: actual=%s expected=%s" % [label, str(actual), str(expected)])


func _assert_true(label: String, cond: bool) -> void:
	if cond:
		Log.d("  PASS %s" % label)
		return
	_failures += 1
	Log.d("  FAIL %s (期望 true)" % label)
