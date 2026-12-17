class_name InputPoll
extends RefCounted

# ============================================================
# 全局鼠标轮询 —— 只干一件事：读 OS 全局鼠标状态，检测
# 「按下 / 松开 / 按住」并发出信号。窗口是穿透的，鼠标事件
# 不进窗口，所以必须用全局轮询而非窗口输入事件。
# 本类不知道鸭子/便便的存在，只报告鼠标，怎么处理交给订阅者。
# ============================================================

signal press_started(gp: Vector2)   # 刚按下（鼠标全局坐标）
signal press_ended(gp: Vector2)     # 刚松开
signal mouse_held(gp: Vector2)      # 按住状态下每帧发出

var _last_pressed: bool = false

# 把轮询状态同步到当前物理按键状态，不发任何边沿信号。
# 进入框选前调用：丢弃「点控制面板按钮那一次」残留的按下/松开。
func reset() -> void:
	_last_pressed = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)

func poll() -> void:
	var pressed: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var gp: Vector2 = DisplayServer.mouse_get_position()
	if pressed and not _last_pressed:
		press_started.emit(gp)
	elif not pressed and _last_pressed:
		press_ended.emit(gp)
	_last_pressed = pressed
	if pressed:
		mouse_held.emit(gp)
