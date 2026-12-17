class_name FenceArea
extends RefCounted

# ============================================================
# 围栏系统 —— 只干一件事：让用户框选一块屏幕区域，沿四边铺栅栏，
# 并给出落在该区域内的鸭子拉屎目标点。
# 框选视觉：Windows 截图式 —— 四块非全屏半透明遮罩窗口
#   Top / Bottom / Left / Right 盖住选区外的区域，选区内露出原桌面。
#   四块的内边缘各画一条白线，拼成完整选区框。
# 输入仍走全局轮询（窗口不接收鼠标事件），状态机沿用已真机验证版。
# ============================================================

signal area_selected(rect: Rect2)   # 框选完成（有效矩形）
signal area_cleared                 # 围栏被清除

# 选择阶段：区分「点击按钮那一次残留的鼠标事件」和「用户真正开始拖拽」
enum SelectPhase { WAIT_RELEASE, READY, DRAGGING }

const MIN_SIZE: float = 60.0        # 小于此尺寸视为误点，取消框选

var _host: Node
var _fence_texture: Texture2D
var _overlay_script: Script = preload("res://FenceOverlay.gd")

var _mask_wins: Array[Window] = []       # 四块遮罩窗口：0=Top 1=Bottom 2=Left 3=Right
var _mask_overlays: Array[Node2D] = []   # 对应绘制节点
var _fence_win: Window = null            # 栅栏窗口（覆盖已选区域）
var _screen: Vector2i = Vector2i.ZERO

var selecting: bool = false
var _phase: SelectPhase = SelectPhase.READY
var _drag_start: Vector2 = Vector2.ZERO
var _drag_cur: Vector2 = Vector2.ZERO
var _saved_cursor: int = DisplayServer.CURSOR_ARROW

var area: Rect2 = Rect2()           # 已确定的围栏矩形（全屏坐标）
var has_area: bool = false

func _init(host: Node) -> void:
	_host = host
	_fence_texture = load("res://assets/fence.png")

# ---------- 框选流程（由 main 路由鼠标事件进来） ----------
func begin_selection() -> void:
	if selecting:
		return
	_clear_fence()
	selecting = true
	# 若点按钮时鼠标仍按着，先进入 WAIT_RELEASE 吞掉那次残留松开
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_phase = SelectPhase.WAIT_RELEASE
	else:
		_phase = SelectPhase.READY
	_drag_start = Vector2.ZERO
	_drag_cur = Vector2.ZERO
	_screen = DisplayServer.screen_get_size()

	# 十字准星：保存旧光标并尝试设置（Windows 下可能被桌面重置，属已知限制）
	_saved_cursor = DisplayServer.cursor_get_shape()
	DisplayServer.cursor_set_shape(DisplayServer.CURSOR_CROSS)

	_create_masks()
	await _host.get_tree().process_frame
	await _host.get_tree().process_frame

	# 初始：尚未拖动 → 四块拼成全屏暗、无白线
	_apply_edges(false)
	_layout_masks(Rect2(Vector2(_screen) * 0.5, Vector2.ZERO))
	for w in _mask_wins:
		if is_instance_valid(w):
			w.visible = true
	print("[Fence] selection started (4-mask)")

func _create_masks() -> void:
	# 内边缘：Top=底(1) Bottom=顶(2) Left=右(3) Right=左(4)
	var edges: Array[int] = [1, 2, 3, 4]
	for i in range(4):
		var w := Window.new()
		w.borderless = true
		w.transparent = true
		w.transparent_bg = true
		w.always_on_top = true
		w.initial_position = Window.WINDOW_INITIAL_POSITION_ABSOLUTE
		w.position = Vector2i.ZERO
		w.size = Vector2i(1, 1)          # 不能给 0 尺寸，先占 1x1
		w.visible = false

		var ov := Node2D.new()
		ov.set_script(_overlay_script)
		ov.set_edge(edges[i])
		w.add_child(ov)

		# 根节点正在 setup children，用 call_deferred 延迟挂树
		_host.get_tree().root.add_child.call_deferred(w)
		_mask_wins.append(w)
		_mask_overlays.append(ov)

func _apply_edges(enabled: bool) -> void:
	var edges: Array[int] = [1, 2, 3, 4]
	for i in range(4):
		if is_instance_valid(_mask_overlays[i]):
			var e: int = edges[i] if enabled else 0
			_mask_overlays[i].set_edge(e)

# 依据选区矩形，实时排布四块遮罩：Top/Bottom 横跨全宽，Left/Right 只占选区高度
func _layout_masks(rect: Rect2) -> void:
	if _mask_wins.size() < 4:
		return
	var w: float = float(_screen.x)
	var h: float = float(_screen.y)
	var x0: float = clampf(rect.position.x, 0.0, w)
	var y0: float = clampf(rect.position.y, 0.0, h)
	var x1: float = clampf(rect.end.x, 0.0, w)
	var y1: float = clampf(rect.end.y, 0.0, h)

	var blocks: Array[Rect2] = [
		Rect2(0.0, 0.0, w, y0),              # Top：选区上方
		Rect2(0.0, y1, w, h - y1),           # Bottom：选区下方
		Rect2(0.0, y0, x0, y1 - y0),         # Left：选区左侧（仅选区高度）
		Rect2(x1, y0, w - x1, y1 - y0),      # Right：选区右侧（仅选区高度）
	]
	for i in range(4):
		var win: Window = _mask_wins[i]
		if not is_instance_valid(win):
			continue
		var b: Rect2 = blocks[i]
		if b.size.x < 1.0 or b.size.y < 1.0:
			win.visible = false              # 选区贴边时该块无需显示
		else:
			win.position = Vector2i(int(b.position.x), int(b.position.y))
			win.size = Vector2i(int(b.size.x), int(b.size.y))
			win.visible = true
		if is_instance_valid(_mask_overlays[i]):
			_mask_overlays[i].queue_redraw()

func on_press(gp: Vector2) -> void:
	if not selecting:
		return
	if _phase == SelectPhase.WAIT_RELEASE:
		return
	if _phase != SelectPhase.READY:
		return
	_phase = SelectPhase.DRAGGING
	_drag_start = gp
	_drag_cur = gp
	_apply_edges(true)
	_update_selection()

func on_hold(gp: Vector2) -> void:
	if not selecting or _phase != SelectPhase.DRAGGING:
		return
	_drag_cur = gp
	_update_selection()

# 松开信号丢失时的兜底：由 main 每帧调用，若左键已松开则结束框选
func poll_tick() -> void:
	if not selecting or _phase != SelectPhase.DRAGGING:
		return
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		on_release(DisplayServer.mouse_get_position())

func on_release(gp: Vector2) -> void:
	if not selecting:
		return
	# 进入框选那次的残留松开：只切换阶段，不产生矩形
	if _phase == SelectPhase.WAIT_RELEASE:
		_phase = SelectPhase.READY
		return
	if _phase != SelectPhase.DRAGGING:
		return
	_drag_cur = gp
	var rect := _rect_from_drag()
	_finish_selection()
	if rect.size.x >= MIN_SIZE and rect.size.y >= MIN_SIZE:
		_build_fence(rect)
		area_selected.emit(rect)
		print("[Fence] area selected: ", rect)
	else:
		print("[Fence] selection too small, cancelled")

# Esc 或再次点击按钮取消框选
func cancel_selection() -> void:
	if selecting:
		_finish_selection()
		print("[Fence] selection cancelled")

func _rect_from_drag() -> Rect2:
	var a := Vector2(minf(_drag_start.x, _drag_cur.x), minf(_drag_start.y, _drag_cur.y))
	var b := Vector2(maxf(_drag_start.x, _drag_cur.x), maxf(_drag_start.y, _drag_cur.y))
	return Rect2(a, b - a)

func _finish_selection() -> void:
	selecting = false
	_phase = SelectPhase.READY
	for w in _mask_wins:
		if is_instance_valid(w):
			w.queue_free()
	_mask_wins.clear()
	_mask_overlays.clear()
	DisplayServer.cursor_set_shape(_saved_cursor)   # 恢复进入框选前的光标

func _update_selection() -> void:
	_layout_masks(_rect_from_drag())

# ---------- 栅栏渲染 ----------
func _build_fence(rect: Rect2) -> void:
	_clear_fence()
	has_area = true
	area = rect
	_fence_win = Window.new()
	_fence_win.borderless = true
	_fence_win.transparent = true
	_fence_win.transparent_bg = true
	_fence_win.initial_position = Window.WINDOW_INITIAL_POSITION_ABSOLUTE
	_fence_win.position = Vector2i(int(rect.position.x), int(rect.position.y))
	_fence_win.size = Vector2i(int(rect.size.x), int(rect.size.y))
	_fence_win.visible = false
	_host.get_tree().root.add_child(_fence_win)
	_tile_fence(_fence_win, rect.size)
	await _host.get_tree().process_frame
	await _host.get_tree().process_frame
	if is_instance_valid(_fence_win):
		_apply_passthrough(_fence_win)
		_fence_win.visible = true
		# 栅栏是最后创建的窗口，默认排在最前；显示后把鸭子/便便/面板移到它前面，
		# 避免半透明栅栏盖住角色产生正片叠底
		if _host.has_method("_raise_actors_above_fence"):
			_host.call("_raise_actors_above_fence")
	print("[Fence] built total=", _fence_win.get_child_count())

# 整窗鼠标穿透：与鸭子/便便一致，用全局轮询交互，不遮挡桌面
func _apply_passthrough(w: Window) -> void:
	var s: Vector2 = Vector2(w.size)
	var region := PackedVector2Array([
		Vector2(0, 0), Vector2(s.x, 0), Vector2(s.x, s.y), Vector2(0, s.y), Vector2(0, 0)
	])
	w.mouse_passthrough_polygon = region

# 沿矩形四边平铺栅栏贴图；sprite 以中心定位，旋转围绕中心，放大靠 scale=ui_scale
func _tile_fence(w: Window, size: Vector2) -> void:
	var seg: Vector2i = DuckConfig.svi(Vector2i(_fence_texture.get_width(), _fence_texture.get_height()))
	var x: float = 0.0
	while x <= size.x + seg.x:
		_add_seg(w, Vector2(x, seg.y * 0.5), 0.0)          # 上边
		_add_seg(w, Vector2(x, size.y - seg.y * 0.5), PI)  # 下边（尖顶朝上）
		x += seg.x
	var y: float = 0.0
	while y <= size.y + seg.x:
		_add_seg(w, Vector2(seg.y * 0.5, y), PI * 0.5)          # 左边
		_add_seg(w, Vector2(size.x - seg.y * 0.5, y), -PI * 0.5) # 右边
		y += seg.x

func _add_seg(w: Window, center: Vector2, rot: float) -> void:
	var s := Sprite2D.new()
	s.texture = _fence_texture
	s.centered = true
	s.scale = Vector2.ONE * DuckConfig.ui_scale
	s.rotation = rot
	s.position = center
	w.add_child(s)

# ---------- 清除 ----------
func clear() -> void:
	_clear_fence()
	area_cleared.emit()

func _clear_fence() -> void:
	if is_instance_valid(_fence_win):
		_fence_win.queue_free()
	_fence_win = null
	has_area = false
	area = Rect2()

# ---------- 给主控制器的拉屎目标 ----------
func random_target() -> Vector2:
	if not has_area:
		return Vector2.ZERO
	var ds: Vector2i = DuckConfig.duck_size()
	var ps: Vector2i = DuckConfig.poop_size()
	var edge: float = DuckConfig.s(60.0) + ps.y / 2.0
	var min_x: float = area.position.x + ds.x / 2.0
	var max_x: float = area.end.x - ds.x / 2.0
	var min_y: float = area.position.y + ds.y / 2.0
	var max_y: float = area.end.y - edge
	if max_x <= min_x or max_y <= min_y:
		return area.get_center()
	return Vector2(randf_range(min_x, max_x), randf_range(min_y, max_y))
