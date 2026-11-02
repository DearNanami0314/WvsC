class_name RunSeed
extends RefCounted

# =========================================================
# 周目种子工具 (Demo 1.4)
# 职责：
#   - roll(): 生成随机种子（多熵源：系统时间 / ticks / randi）
#   - parse(text): 把玩家输入转成种子整数
#       * 空字符串 → 0（0 在 RunState 中表示"随机"）
#       * 纯数字且在 int64 范围内 → 该数字
#       * 其它（超长数字 / 字母字符串）→ 稳定哈希
# 种子驱动塔罗洗牌等随机配置；存档保存种子以复现同一局
# =========================================================


## 生成随机种子
static func roll() -> int:
	return int(Time.get_unix_time_from_system()) ^ randi() ^ int(Time.get_ticks_usec())


## 解析玩家输入为种子（0 = 随机）
static func parse(text: String) -> int:
	var t := text.strip_edges()
	if t.is_empty():
		return 0
	# 纯数字且不超过 18 位（避免 int64 溢出）→ 直接用数字
	if _is_digits(t) and t.length() <= 18:
		return t.to_int()
	# 字母 / 超长 → 稳定哈希（保证同字符串同种子）
	return absi(t.hash())


## 是否全部为数字字符
static func _is_digits(s: String) -> bool:
	if s.is_empty():
		return false
	for i in range(s.length()):
		var c := s[i]
		if c < "0" or c > "9":
			return false
	return true
