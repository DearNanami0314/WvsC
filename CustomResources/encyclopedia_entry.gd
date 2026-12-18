class_name EncyclopediaEntry
extends Resource

# =========================================================
# 百科条目 (Demo 1.9-P4)
# 职责：静态概念/规则条目；状态与词条从现有注册表动态生成
# =========================================================

@export var id: String = ""
@export var category: String = "concept"
@export var title: String = ""
@export_multiline var summary: String = ""
@export_multiline var body: String = ""
@export var keywords: PackedStringArray = PackedStringArray()
