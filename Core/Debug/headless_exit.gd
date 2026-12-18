extends RefCounted

# =========================================================
# Headless 退出辅助（Godot 4.7.2 workaround）
# 4.7.2 在退出清理脚本依赖时存在 use-after-free（上游 #117975，
# 4.8 由 PR #120976 修复），表现为打印 ALL PASS 后随机
# 0xC0000409 / access violation @ GDScriptLanguage::finish。
# 测试成功时已无状态需要保存，直接结束进程，跳过有缺陷的引擎清理。
# 失败分支仍走正常 quit(非 0)，保证 CI 能拿到失败退出码。
# =========================================================

static func success() -> void:
	# Windows：TerminateProcess 退出码为 0，直接跳过有缺陷的清理。
	# 其他平台 SIGKILL 会变成 137，因此回退正常 quit。
	if OS.get_name() == "Windows":
		OS.kill(OS.get_process_id())
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		tree.quit(0)
