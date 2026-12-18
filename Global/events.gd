extends Node
# =========================================================
# 全局事件总线（Autoload: Events）
# 作用：解耦系统之间的直接引用，让战斗/UI/卡牌通过信号通信
# =========================================================
# -------------------------
# 卡牌交互相关
# -------------------------
# 开始拖拽一张卡（参数：卡牌UI实例）
signal card_drag_started(card_ui)
# 结束拖拽一张卡
signal card_drag_ended(card_ui)
# 进入瞄准状态（如单体目标牌）
signal card_aim_started(card_ui)
# 结束瞄准状态
signal card_aim_ended(card_ui)
# 卡牌已被正式打出（参数：卡牌数据实例）
signal card_played(card)
signal skill_resolve_started(cards: Array, pattern_type: int)
signal skill_resolved(pattern_type: int, skill_name: String, total_damage: int, cards: Array)
signal skill_resolve_finished(cards: Array, pattern_type: int, results: Array)
# 技能槽位变化（商店学习/事件替换/移除技能）
signal skill_slots_changed
# 卡牌被选中
signal card_selected(card)
# 卡牌取消选中
signal card_unselected(card)
# 请求打出当前选中的牌组
signal play_cards_requested(cards: Array)
# 请求弃置当前选中的牌组（弃牌阶段）
signal discard_cards_requested(cards: Array)
# 弃牌阶段设置选牌上限（player_controller 发出，hand_ui 监听）
signal discard_limit_set(count: int)
# 请求理牌（hand_ui 按键发出，player_controller 监听 → hand_manager.sort_hand）
signal sort_hand_requested
# 当前选牌对应的技能预览发生变化
signal skill_preview_updated(pattern_type: int, skill_name: String, target_type: String, cards: Array)
# 请求切换主动型牌的技能（特殊↔通用）
signal skill_toggle_requested
# 请求按目标上下文施放当前技能
signal skill_cast_requested(cards: Array, target_context: Dictionary)
# 当前选牌组成的牌型变化
signal pattern_updated(pattern_type: int, pattern_text: String)
# 操作不合法时在牌型提示位置显示的临时错误文案
signal pattern_error_requested(message: String)
# 当前选牌满足的全部牌型候选（按优先级降序，如 同花顺 = [同花, 顺子]）
signal pattern_candidates_updated(candidates: Array)
# 请求切换多牌型候选（右键 skill token 发出 → HandUI 循环切换）
signal pattern_toggle_requested
# 请求显示卡牌提示信息（tooltip）
signal card_tooltip_requested(card)
# 请求隐藏提示信息
signal tooltip_hide_requested
# -------------------------
# 玩家流程相关
# -------------------------
# 玩家本回合抽牌流程完成
signal player_hand_drawn
# 玩家本回合弃牌流程完成
signal player_hand_discarded
# 玩家手牌内容变化（参数：当前手牌数组拷贝）
signal hand_changed(cards: Array)
# -------------------------
# 手牌区交互式选择（受伤弃手牌等复用弃牌阶段的选牌高亮）
# -------------------------
# 进入手牌选择模式（prompt: 提示文案, min/max: 选牌数量约束）
signal hand_selection_started(prompt: String, min_count: int, max_count: int)
# 选择中数量变化（current: 已选数, min/max: 约束）
signal hand_selection_count_changed(current: int, min_count: int, max_count: int)
# 玩家点击"确认选择"按钮（由 PlayerHUD 发射）
signal hand_selection_confirm_pressed
# 退出手牌选择模式
signal hand_selection_ended
# 玩家点击“结束回合”
signal player_turn_ended
# 玩家受到伤害（用于红闪、音效等表现）
# 玩家死亡
signal player_died

# -------------------------
# 牌堆相关
# -------------------------
# 抽到一张牌（参数：卡牌实例）
signal card_drawn(card)
# 抽牌失败（就绪牌堆为空）
signal draw_failed
# 弃置一张牌（参数：卡牌实例, 原因）
signal card_discarded(card, reason: String)
# 牌堆数量变化（参数：就绪牌堆数量, 弃牌堆数量）
signal deck_count_changed(draw_count: int, discard_count: int)
# 销毁区数量变化（参数：销毁区数量）
signal destroy_count_changed(count: int)
# 一张牌被销毁（移入销毁区）（参数：卡牌）。用于持有型(buff)效果即时失效
signal card_destroyed(card)
# 一张牌发生变化（参数：卡牌, CardTransform；transform=null 表示变化过期）
signal card_transformed(card, transform)
# 卡牌状态变化（参数：卡牌, CardStatusInstance；status=null 表示批量移除/过期）
signal card_status_changed(card, status)
# 随从获得/切换（参数：当前出战随从 id；空字符串表示无）
signal companion_changed(companion_id: String)
# 天气/场地变化（参数：天气id, 天气剩余, 场地id, 场地剩余）
signal environment_changed(weather_id: String, weather_remaining: int, field_id: String, field_remaining: int)
# 天气/场地事件（event: applied/replaced/refreshed/expired/reverted；kind: 0天气/1场地）
signal environment_event(event: String, kind: int, environment_id: String)
# -------------------------
# 敌人流程相关
# -------------------------
# 敌方意图变化（参数：序号, 动作类型 "attack"/"defend", 数值如伤害量）
signal enemy_intent_changed(enemy_index: int, action: String, value: int)
# 单个敌人动作执行完成（参数：敌人实例, 序号）
signal enemy_action_completed(enemy, enemy_index: int)
# 敌方整回合执行完成
signal enemy_turn_ended
# 敌方死亡（参数：序号, 死亡来源标签）
signal enemy_died(enemy_index: int)
# 敌方时间条位置变化（参数：序号, 当前位置）
signal enemy_time_bar_changed(enemy_index: int, position: int)
# 敌方时间条触发技能（参数：序号, 技能ID）
signal enemy_time_bar_triggered(enemy_index: int, skill_id: String)
# -------------------------
# 回合与阶段相关
# -------------------------
# 某方回合开始（参数：Phase.Side 枚举值）
signal turn_started(side)
# 某方回合结束
signal turn_ended(side)
# 玩家回合内阶段切换（参数：Phase.PlayerPhase 枚举值）
signal phase_changed(phase)
# 请求推进到下一阶段（UI按钮触发）
signal phase_advance_requested

# -------------------------
# 战斗结果相关
# -------------------------
# 请求显示战斗结束面板
# text: 显示文案，如 "Victorious!" / "Game Over!"
# type: 面板类型（胜利/失败）
signal battle_over_screen_requested(text: String, type)

# -------------------------
# BattleAPI 委托信号 (Demo 0.6)
# -------------------------
# 伤害已被结算
# source: 伤害来源标签, target: 目标节点名, amount: 原始值, final: 最终值
# damage_type: slash/pierce/blunt(物理) / burn/freeze/poison(DoT) / force/psychic/radiant/necrotic
# 监听者可凭 DamageTypes.is_physical() 过滤 DoT（例如嗜血护符只响应物理攻击）
signal damage_dealt(source: String, target: String, amount: int, final_amount: int, damage_type: String)
# 伤害即将结算（护甲吸收之前；同步窗口，用于腐蚀等词条）
signal damage_incoming(source: String, target_node: Node, amount: int, damage_type: String)
# 治疗已被结算（amount: 请求值, actual: 实际生效值）
signal heal_applied(amount: int, actual: int)
# 护甲已被添加（target: 目标, amount: 数量）
signal block_added(target: String, amount: int)
# 护甲已被削弱（target: 目标, amount: 数量）
signal block_stripped(target: String, amount: int)
# 额外抽牌已执行（count: 张数）
signal cards_drawn(count: int)

# -------------------------
# 日志相关
# -------------------------
# 追加一条战斗日志（用于右下角 Log 面板）
signal battle_log_appended(message: String)

# -------------------------
# 探索系统相关 (Demo 1.0)
# -------------------------
# 叙事文本展示（参数：正文, 标题, 说话人）
signal narrative_displayed(text: String, title: String, speaker: String)
# 玩家点击叙事面板的"继续"按钮
signal narrative_continue_requested
# 进入了一个节点（参数：节点ID）
signal node_entered(node_id: String)
# 周目完成
signal run_completed
# 周目失败
signal run_failed
# 金币变化（参数：当前金币数）
signal gold_changed(amount: int)
# 战斗结束返回探索（参数：结果文案）
signal battle_returned(result: String)
# 事件选项展示（参数：节点ID）
signal event_choice_presented(node_id: String)
# 玩家选择了某个选项（参数：选项索引）
signal event_choice_selected(index: int)
# 商店开启（参数：节点ID）
signal shop_opened(node_id: String)
# 商店关闭
signal shop_closed

# -------------------------
# 塔罗牌相关 (Demo 1.1)
# -------------------------
# 翻开一张塔罗牌（参数：card_id, stage_index）
signal tarot_card_revealed(card_id: String, stage_index: int)
# 翻牌动画完成可进入入口节点（参数：TarotCard 实例）
# 注：不用 TarotCard 类型以避免 autoload 阶段 class_name 注册顺序问题
signal tarot_ready_to_enter_node(card)
# 关塔罗牌组初始化（参数：stage_index, card_count）
signal tarot_deck_initialized(stage_index: int, card_count: int)
# 洗牌完成（参数：stage_index）
signal tarot_deck_shuffled(stage_index: int)
# 当前牌消化完成（参数：card_id）
signal tarot_card_consumed(card_id: String)
# 操控效果已应用（参数：manipulation_type, target_card_id）
signal tarot_manipulation_applied(manipulation_type: String, target_card_id: String)
# 关卡完成（参数：stage_index）
signal tarot_stage_completed(stage_index: int)
# 玩家点击塔罗牌堆按钮（UI → ExplorationManager/RunManager）
signal tarot_pile_clicked


# -------------------------
# 塔罗抽牌视图 (Demo 1.4)
# -------------------------
# 抽牌视图已显示
signal tarot_view_shown
# 开始一次抽牌（参数：是否首抽）
signal tarot_draw_started(is_first_draw: bool)
# 当前三选一选项就绪（参数：card_id 数组）
signal tarot_choices_ready(choices: Array)
# 玩家选中某张牌（参数：card_id）
signal tarot_choice_selected(card_id: String)
# 路径更新（参数：path_slots 的 card_id 数组）
signal tarot_path_updated(path_ids: Array)
# 效果牌结算完成（参数：card_id）
signal tarot_effect_resolved(card_id: String)
# 选中了节点牌，请求进入对应节点（参数：card_id, entry_node_id）
signal tarot_node_selected(card_id: String, entry_node_id: String)


## 追加一条战斗日志 — 转发到 Log.s() 并广播信号
## category 参考（参考 _category_color）：
##   TURN / HAND / SKILL / STATUS / DAMAGE / DEATH / RESULT / SYSTEM
func append_battle_log(message: String, category: String = "GENERAL") -> void:
	if message.is_empty():
		return
	Log.s(message, category)
	battle_log_appended.emit(message)
