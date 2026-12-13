class_name DuckConfig
extends RefCounted

# ============================================================
# 全局配置 —— 只干一件事：集中存放所有可调常量
# 各模块统一通过 DuckConfig.XXX 访问，避免魔法数字散落各处
# ============================================================

# 尺寸
const DUCK_SIZE := Vector2i(78, 98)
const POOP_SIZE := Vector2i(40, 33)

# 数量与时间（秒）
const POOP_MAX := 15
const MAGGOT_TIME := 300.0
const POOP_MIN := 60.0
const POOP_MAX_T := 300.0
const CLEAN_ANIM_TIME := 0.5

# 屏幕边缘留白
const EDGE_MARGIN := 16
