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

# ============================================================
# 屏幕占比缩放：以基准宽度 DESIGN_WIDTH 为准，保证鸭子/便便/栅栏
# 在不同分辨率屏幕上占屏幕的比例一致。当前屏(1920宽) scale=1，视觉不变。
# 所有像素尺寸统一经 s()/si()/sv() 换算，禁止在别处写死缩放倍数。
# ============================================================
const DESIGN_WIDTH := 1920.0
const SCALE_MIN := 0.5
const SCALE_MAX := 3.0

static var ui_scale: float = 1.0

# 启动时按屏幕宽度算一次（占比一致 = 屏幕越宽元素等比放大）
static func configure(screen: Vector2i) -> void:
	ui_scale = clampf(float(screen.x) / DESIGN_WIDTH, SCALE_MIN, SCALE_MAX)

static func s(n: float) -> float:
	return n * ui_scale

static func si(n: int) -> int:
	return int(round(n * ui_scale))

static func sv(v: Vector2) -> Vector2:
	return v * ui_scale

static func svi(v: Vector2i) -> Vector2i:
	return Vector2i(si(v.x), si(v.y))

# 缩放后的鸭子/便便尺寸（各模块统一取这里，避免各自换算）
static func duck_size() -> Vector2i:
	return svi(DUCK_SIZE)

static func poop_size() -> Vector2i:
	return svi(POOP_SIZE)
