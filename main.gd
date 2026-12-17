extends Node

# ============================================================
# DuckPet 主控制器  ——  Sprite 版（PS1/PS2 低多边形贴图）
# 多窗口架构：鸭子1窗口 + 每坨便便1窗口，各自单矩形鼠标穿透
# 全屏透明、不置顶、单显示器
# ============================================================

# 常量统一定义在 Config.gd（DuckConfig），本文件只做状态调度

var quack_sound: AudioStream       # 鸭子叫声
var audio_player: AudioStreamPlayer
var poop_sound: AudioStream        # 拉便便音效
var poop_audio_player: AudioStreamPlayer
var duck_texture: Texture2D       # 身体（无脚）
var duck_foot_l_tex: Texture2D    # 左脚
var duck_foot_r_tex: Texture2D    # 右脚

enum DuckState { IDLE, WALK, POOP, WALK_AWAY, DRAGGING }
var duck_state: DuckState = DuckState.IDLE

var duck_win: Window = null
var duck_sprite: Sprite2D = null      # 身体层
var foot_l_sprite: Sprite2D = null    # 左脚
var foot_r_sprite: Sprite2D = null    # 右脚
var duck_pos: Vector2 = Vector2.ZERO
var walk_phase: float = 0.0           # 走路摆动相位
var walk_away_start: Vector2 = Vector2.ZERO
var walk_away_target: Vector2 = Vector2.ZERO
var walk_away_t: float = 0.0
var struggle_t: float = 0.0           # 点击挣扎动画剩余时间

var poop_system: PoopSystem = null   # 便便系统：生成/生蛆/清理
var fence: FenceArea = null          # 围栏系统：框选范围/铺栅栏/框内拉屎目标

var timer_next_poop: float = 0.0
var walk_target: Vector2 = Vector2.ZERO
var walk_speed: float = 90.0
var drag_offset: Vector2 = Vector2.ZERO
var poop_anim_t: float = 0.0
var paused: bool = false

# 演示模式：仅 --demo 参数启用，缩短计时器以便快速验证，正式运行不受影响
var demo_mode: bool = false
# 加速模式（托盘菜单切换）：拉屎间隔与生蛆时间缩短至 1 分钟
var fast_mode: bool = false
var muted: bool = false
var control_panel: Window = null
var control_panel_script: Script = preload("res://ControlPanel.gd")
# 测试模式：仅 --test 参数启用，鸭子静止、预置便便，专测鼠标交互
var test_mode: bool = false
var input_poll: InputPoll = null       # 全局鼠标轮询（只负责报告鼠标事件）

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	demo_mode = args.has("--demo")
	test_mode = args.has("--test")
	if demo_mode:
		walk_speed = 160.0
	# 全局鼠标轮询：连接三个信号到主控制器的处理逻辑
	input_poll = InputPoll.new()
	input_poll.press_started.connect(_on_press_started)
	input_poll.press_ended.connect(_on_press_ended)
	input_poll.mouse_held.connect(_on_mouse_held)
	# 鸭子叫声
	quack_sound = load("res://assets/quack.mp3")
	audio_player = AudioStreamPlayer.new()
	audio_player.stream = quack_sound
	audio_player.bus = "Master"
	add_child(audio_player)
	# 拉便便音效：独立播放器，走 Master 总线，自动受静音开关控制
	poop_sound = load("res://assets/poop_sfx.mp3")
	poop_audio_player = AudioStreamPlayer.new()
	poop_audio_player.stream = poop_sound
	poop_audio_player.bus = "Master"
	add_child(poop_audio_player)

	# 身体层用补丁图：嘴部实心、脚洞用腹部色填实，脚摆动时不穿帮也无双影
	duck_texture = load("res://assets/duck_body_patched_l.png")
	duck_foot_l_tex = load("res://assets/duck_foot_l_l.png")
	duck_foot_r_tex = load("res://assets/duck_foot_r_l.png")
	# 便便系统：生成/生蛆/清理独立封装，主控制器只调度
	poop_system = PoopSystem.new(self, load("res://assets/poop_final_s.png"))
	poop_system.configure_modes(demo_mode, fast_mode)
	poop_system.poop_removed.connect(_on_poop_removed)
	# 围栏系统：框选拉屎范围（_ctrl 面板按钮切换）
	fence = FenceArea.new(self)
	fence.area_selected.connect(_on_fence_area_selected)
	fence.area_cleared.connect(_on_fence_area_cleared)

	var screen := DisplayServer.screen_get_size()
	# 统一缩放：按屏幕宽度算一次 ui_scale（占比一致），之后所有尺寸走 DuckConfig.s*
	DuckConfig.configure(screen)
	walk_speed = DuckConfig.s(walk_speed)
	var ds: Vector2i = DuckConfig.duck_size()
	var edge: float = DuckConfig.s(DuckConfig.EDGE_MARGIN)
	duck_pos = Vector2(
		randf_range(edge + ds.x/2, screen.x - edge - ds.x/2),
		randf_range(edge + ds.y/2, screen.y - edge - ds.y/2)
	)
	# 用 deferred 避免 root 正在 set up children 时 add_child 失败
	call_deferred("_setup_duck_window")
	call_deferred("_setup_control_panel")
	_reset_timer()
	if demo_mode:
		# 预置两坨便便，居中偏下排列，方便演示展示
		call_deferred("_demo_prepare")
	elif test_mode:
		call_deferred("_test_prepare")

# 测试模式：鸭子固定在屏幕中央，预置一坨便便在右下方，静止等待鼠标输入
func _test_prepare() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var screen := DisplayServer.screen_get_size()
	duck_pos = Vector2(screen.x / 2.0, screen.y / 2.0)
	_apply_duck_position()
	poop_system.spawn(Vector2(screen.x / 2.0 + 180, screen.y / 2.0 + 100))
	print("[DuckPet] test mode ready")

func _demo_prepare() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var screen := DisplayServer.screen_get_size()
	var cx: float = screen.x / 2.0
	var cy: float = screen.y / 2.0
	# 演示时把鸭子固定在屏幕中央偏上，便于取景
	duck_pos = Vector2(cx, cy - 120)
	_apply_duck_position()
	poop_system.spawn(Vector2(cx - 140, cy + 110))
	poop_system.spawn(Vector2(cx + 140, cy + 110))
	# 9秒后自动抓图（确保鸭子已走到目标并拉屎，展示屁股下生成）
	await get_tree().create_timer(9.0).timeout
	_demo_capture()
	# 再抓一组走路动画帧（放大拼图，验证脚部摆动）
	_demo_capture_walk_frames()

# 连续抓 4 帧鸭子窗口，放大拼成一张，展示左右脚交替摆动
func _demo_capture_walk_frames() -> void:
	if duck_win == null or not is_instance_valid(duck_win):
		return
	# 强制进入走路状态并给一个远目标，保证持续行走
	duck_state = DuckState.WALK
	var screen := DisplayServer.screen_get_size()
	walk_target = Vector2(screen.x * 0.85, screen.y * 0.5)
	walk_phase = 0.0
	var frames: Array[Image] = []
	for i in range(4):
		await get_tree().create_timer(0.13).timeout
		var tex: Texture2D = duck_win.get_texture()
		if tex:
			var im: Image = tex.get_image()
			frames.append(im)
	if frames.is_empty():
		return
	# 放大 5 倍横向拼接（最近邻保像素感）
	var scale := 5
	var fw: int = DuckConfig.duck_size().x * scale
	var fh: int = DuckConfig.duck_size().y * scale
	var gap := 10
	var canvas := Image.create(fw * frames.size() + gap * (frames.size()+1), fh + gap*2, false, Image.FORMAT_RGBA8)
	canvas.fill(Color(0.12, 0.13, 0.17, 1.0))
	for i in range(frames.size()):
		var big := frames[i].duplicate()
		big.resize(fw, fh, Image.INTERPOLATE_NEAREST)
		canvas.blend_rect(big, Rect2i(0,0,fw,fh), Vector2i(gap + i*(fw+gap), gap))
	canvas.save_png(ProjectSettings.globalize_path("user://demo_walk_frames.png"))
	print("[DuckPet] walk frames saved")

# 把各透明窗口的渲染内容叠加到一张模拟桌面图，验证真实渲染效果
func _demo_capture() -> void:
	var screen := DisplayServer.screen_get_size()
	var canvas := Image.create(screen.x, screen.y, false, Image.FORMAT_RGBA8)
	# 模拟桌面背景（深蓝灰渐变）
	for y in range(screen.y):
		var t: float = float(y) / float(screen.y)
		var col := Color(0.16 + t * 0.06, 0.20 + t * 0.06, 0.28 + t * 0.08, 1.0)
		for x in range(screen.x):
			canvas.set_pixel(x, y, col)

	# 叠加每个窗口的渲染纹理
	var wins: Array[Window] = []
	if is_instance_valid(duck_win):
		wins.append(duck_win)
	for d in poop_system.poops:
		var w: Window = d["window"]
		if is_instance_valid(w):
			wins.append(w)
	for w in wins:
		await get_tree().process_frame
		var vptex: Texture2D = w.get_texture()
		if vptex == null:
			continue
		var im: Image = vptex.get_image()
		var p: Vector2i = w.position
		# blend_rect 处理透明叠加
		canvas.blend_rect(im, Rect2i(0, 0, im.get_width(), im.get_height()), Vector2i(p.x, p.y))

	var out := ProjectSettings.globalize_path("user://demo_capture.png")
	canvas.save_png(out)
	print("[DuckPet] demo capture saved: ", out, " windows=", wins.size())
	# 单独抓控制面板窗口（放大3倍）便于查看按钮
	if is_instance_valid(control_panel):
		await get_tree().process_frame
		var ptex: Texture2D = control_panel.get_texture()
		if ptex:
			var pim: Image = ptex.get_image()
			var big := pim.duplicate()
			big.resize(pim.get_width()*3, pim.get_height()*3, Image.INTERPOLATE_NEAREST)
			big.save_png(ProjectSettings.globalize_path("user://panel_capture.png"))
			print("[DuckPet] panel capture saved")

func _process(delta: float) -> void:
	# 框选期间：照常轮询鼠标（用于画选区），但冻结鸭子状态机；Esc 取消
	if fence != null and fence.selecting:
		input_poll.poll()
		fence.poll_tick()   # 兜底：松开信号丢失时也能结束框选
		if Input.is_key_pressed(KEY_ESCAPE):
			fence.cancel_selection()
			_refresh_panel()
		return
	if paused:
		return
	# 全局鼠标轮询（窗口设为穿透，事件不进窗口，故用 OS 全局状态读鼠标）
	input_poll.poll()
	_update_struggle(delta)
	if test_mode:
		# 静止测试：不自动游走拉屎
		poop_system.update_clean_anims(delta)
		return
	match duck_state:
		DuckState.IDLE:
			_process_idle(delta)
		DuckState.WALK:
			_process_walk(delta)
		DuckState.POOP:
			_process_poop(delta)
		DuckState.WALK_AWAY:
			_process_walk_away(delta)
		DuckState.DRAGGING:
			pass
	poop_system.update_maggots()
	poop_system.update_clean_anims(delta)

# 点击鸭子后的挣扎动画：双脚快速交替摆动 + 身体抖动，覆盖常规动画
func _update_struggle(delta: float) -> void:
	if struggle_t <= 0.0:
		return
	struggle_t -= delta
	var center := Vector2(DuckConfig.duck_size().x / 2.0, DuckConfig.duck_size().y / 2.0)
	# 高频摆动，随时间衰减
	var intensity: float = maxf(struggle_t, 0.0) / 0.5
	var phase: float = (0.5 - maxf(struggle_t, 0.0)) * 40.0
	var sw_l: float = sin(phase) * 7.5 * intensity * DuckConfig.ui_scale
	var sw_r: float = sin(phase + PI) * 7.5 * intensity * DuckConfig.ui_scale
	if foot_l_sprite: foot_l_sprite.position = center + Vector2(sw_l, -absf(sw_l) * 0.6)
	if foot_r_sprite: foot_r_sprite.position = center + Vector2(sw_r, -absf(sw_r) * 0.6)
	if duck_sprite:
		duck_sprite.position = center + Vector2(sin(phase * 0.7) * 2.25 * intensity * DuckConfig.ui_scale, 0.0)
	if struggle_t <= 0.0:
		_reset_legs()
		if duck_sprite: duck_sprite.position = center

# 鼠标轮询信号回调：框选期间全部转给围栏系统，否则处理鸭子/便便
func _on_press_started(gp: Vector2) -> void:
	if fence != null and fence.selecting:
		fence.on_press(gp)
		return
	_on_duck_press(gp)
	poop_system.try_press(gp)

# 松开瞬间：结束拖拽 / 结束框选
func _on_press_ended(gp: Vector2) -> void:
	if fence != null and fence.selecting:
		fence.on_release(gp)
		return
	_on_duck_release(gp)

# 按住期间每帧：框选则更新选区，否则拖拽鸭子
func _on_mouse_held(gp: Vector2) -> void:
	if fence != null and fence.selecting:
		fence.on_hold(gp)
		return
	if duck_state == DuckState.DRAGGING:
		_on_duck_motion(gp)

# 轮询托盘命令文件（Python 托盘进程写入）
# ---------- 可视化控制面板 ----------
func _setup_control_panel() -> void:
	var screen := DisplayServer.screen_get_size()
	control_panel = Window.new()
	control_panel.set_script(control_panel_script)
	control_panel.setup(self, screen)
	get_tree().root.add_child(control_panel)

# 控制面板按钮回调
func toggle_pause() -> void:
	paused = not paused
	print("[DuckPet] paused=", paused)

func toggle_fast() -> void:
	fast_mode = not fast_mode
	poop_system.configure_modes(demo_mode, fast_mode)
	if not demo_mode:
		_reset_timer()
	print("[DuckPet] fast_mode=", fast_mode)

func toggle_volume() -> void:
	muted = not muted
	var idx: int = AudioServer.get_bus_index("Master")
	if idx >= 0:
		AudioServer.set_bus_mute(idx, muted)
	print("[DuckPet] muted=", muted)

func quit_game() -> void:
	get_tree().quit()

# 围栏开关：未框选→进入框选；框选中→取消；已设围栏→清除
func toggle_fence() -> void:
	if fence == null:
		return
	if fence.selecting:
		fence.cancel_selection()
	elif fence.has_area:
		fence.clear()
	else:
		# 丢弃「点按钮那一次」的按下/松开残留边沿，避免误触发框选结束
		input_poll.reset()
		fence.begin_selection()
	_refresh_panel()

func _on_fence_area_selected(_rect: Rect2) -> void:
	# 框选完成后鸭子可能正在别的区域走路，重新取一个框内目标
	if duck_state == DuckState.WALK:
		walk_target = fence.random_target()
	_refresh_panel()

func _on_fence_area_cleared() -> void:
	_refresh_panel()

# 栅栏窗口最后创建、默认排在最上层。把它底下的角色窗口提到前面，
# 让鸭子/便便盖住栅栏，避免半透明贴图重叠处出现正片叠底变暗。
func _raise_actors_above_fence() -> void:
	if fence == null or not fence.has_area:
		return
	# 依次提升：鸭子 → 已有便便 → 控制面板（控制面板保持最上，便于点击）
	if is_instance_valid(duck_win):
		DisplayServer.window_move_to_foreground(duck_win.get_window_id())
	if poop_system != null:
		for d in poop_system.poops:
			var w: Window = d["window"]
			if is_instance_valid(w):
				DisplayServer.window_move_to_foreground(w.get_window_id())
	if is_instance_valid(control_panel):
		DisplayServer.window_move_to_foreground(control_panel.get_window_id())

func _refresh_panel() -> void:
	if is_instance_valid(control_panel):
		control_panel.call("_refresh")

func _process_idle(_delta: float) -> void:
	timer_next_poop -= _delta
	if duck_sprite:
		# 呼吸：轻微缩放
		var s: float = 1.0 + sin(Time.get_ticks_msec() / 500.0) * 0.015
		duck_sprite.scale = Vector2(s, s) * DuckConfig.ui_scale
	if timer_next_poop <= 0 and poop_system.count() < DuckConfig.POOP_MAX:
		_start_walk()

func _process_walk(delta: float) -> void:
	var dir: Vector2 = walk_target - duck_pos
	var dist: float = dir.length()
	var step: float = walk_speed * delta
	# 步子能覆盖剩余距离时直接吸附到目标：否则低帧率下会越过目标、下一帧反向，
	# 反复来回震荡（鸭子左右抽搐）且 dist 永远 >2，卡在走路状态无法开始拉屎
	if dist <= step or dist < 2.0:
		duck_pos = walk_target
		_apply_duck_position()
		_reset_legs()
		_start_poop()
	else:
		duck_pos += dir.normalized() * step
		_apply_duck_position()
		# 朝向：走左时水平翻转全部三层
		var flip: bool = dir.x < 0
		if duck_sprite: duck_sprite.flip_h = flip
		if foot_l_sprite: foot_l_sprite.flip_h = flip
		if foot_r_sprite: foot_r_sprite.flip_h = flip
		# 左右脚交替迈步动画
		walk_phase += delta * 10.0
		_animate_legs()

# 行走：两脚交替前摆抬起 / 后撑落地，身体随步频轻微起伏
func _animate_legs() -> void:
	var center := Vector2(DuckConfig.duck_size().x / 2.0, DuckConfig.duck_size().y / 2.0)
	var swing_l: float = sin(walk_phase)
	var swing_r: float = sin(walk_phase + PI)
	# 前摆的脚抬起并前伸，后撑的脚留在原地
	var u: float = DuckConfig.ui_scale
	var lift_l: float = maxf(0.0, swing_l) * 4.5 * u
	var lift_r: float = maxf(0.0, swing_r) * 4.5 * u
	if foot_l_sprite:
		foot_l_sprite.position = center + Vector2(swing_l * 4.5 * u, -lift_l)
	if foot_r_sprite:
		foot_r_sprite.position = center + Vector2(swing_r * 4.5 * u, -lift_r)
	if duck_sprite:
		# 身体随两步一循环轻微颠簸
		duck_sprite.position = center + Vector2(0.0, -absf(sin(walk_phase)) * 2.25 * u)

func _reset_legs() -> void:
	var center := Vector2(DuckConfig.duck_size().x / 2.0, DuckConfig.duck_size().y / 2.0)
	if foot_l_sprite: foot_l_sprite.position = center
	if foot_r_sprite: foot_r_sprite.position = center
	if duck_sprite: duck_sprite.position = center

func _process_poop(delta: float) -> void:
	poop_anim_t -= delta
	if duck_sprite:
		var s: float = 1.0 - 0.06 * (1.0 - maxf(poop_anim_t, 0.0) / 0.5)
		duck_sprite.scale = Vector2(s, s) * DuckConfig.ui_scale
	if poop_anim_t <= 0:
		# 便便落在鸭子两脚中间、屁股正下方（鸭子窗口中心 x，向下约 60px 到脚的高度）
		var drop_pos := Vector2(duck_pos.x, duck_pos.y + DuckConfig.s(60.0))
		poop_system.spawn(drop_pos)
		if poop_audio_player:
			poop_audio_player.play()
			print("[DuckPet] poop sfx played")
		_reset_timer()
		# 拉完后平滑走开一小步，避免站在便便上（与走路动画一致）
		_start_walk_away()
		if duck_sprite:
			duck_sprite.scale = Vector2.ONE * DuckConfig.ui_scale

# 拉完后平滑走开：0.45秒内走34px，双脚摆动，与去拉屎的走路动画一致
func _start_walk_away() -> void:
	var step_dir: float = 1.0 if duck_sprite == null or not duck_sprite.flip_h else -1.0
	walk_away_start = duck_pos
	var ds: Vector2i = DuckConfig.duck_size()
	var edge: float = DuckConfig.s(DuckConfig.EDGE_MARGIN)
	var screen := DisplayServer.screen_get_size()
	# 走开的可活动左右边界：默认屏幕边缘；有围栏时收窄到围栏内，
	# 保证鸭子拉完屎走开也不越出栅栏视觉范围（手动拖动不受此限）。
	var lo: float = edge + ds.x / 2.0
	var hi: float = screen.x - edge - ds.x / 2.0
	if fence != null and fence.has_area:
		lo = maxf(lo, fence.area.position.x + ds.x / 2.0)
		hi = minf(hi, fence.area.end.x - ds.x / 2.0)
	walk_away_target = Vector2(
		clampf(duck_pos.x + step_dir * DuckConfig.s(51.0), lo, hi),
		duck_pos.y
	)
	walk_away_t = 0.0
	duck_state = DuckState.WALK_AWAY
	print("[DuckPet] walk away start from ", walk_away_start, " to ", walk_away_target)
	# 朝向与走开方向一致
	if duck_sprite: duck_sprite.flip_h = step_dir < 0
	if foot_l_sprite: foot_l_sprite.flip_h = step_dir < 0
	if foot_r_sprite: foot_r_sprite.flip_h = step_dir < 0

func _process_walk_away(delta: float) -> void:
	walk_away_t += delta / 0.45
	var t: float = clampf(walk_away_t, 0.0, 1.0)
	# smoothstep 缓动，起步和停下都平滑
	var e: float = t * t * (3.0 - 2.0 * t)
	duck_pos = walk_away_start.lerp(walk_away_target, e)
	_apply_duck_position()
	walk_phase += delta * 10.0
	_animate_legs()
	if t >= 1.0:
		_reset_legs()
		duck_state = DuckState.IDLE
		print("[DuckPet] walk away done at ", duck_pos)

func _reset_timer() -> void:
	if demo_mode:
		timer_next_poop = randf_range(3.0, 5.0)
	elif fast_mode:
		timer_next_poop = 60.0
	else:
		timer_next_poop = randf_range(DuckConfig.POOP_MIN, DuckConfig.POOP_MAX_T)

func _start_walk() -> void:
	var screen := DisplayServer.screen_get_size()
	var ds: Vector2i = DuckConfig.duck_size()
	var edge: float = DuckConfig.s(DuckConfig.EDGE_MARGIN)
	if fence != null and fence.has_area:
		# 围栏模式：目标落在框内（已内缩，保证鸭身和便便都在框里）
		walk_target = fence.random_target()
	else:
		walk_target = Vector2(
			randf_range(edge + ds.x/2, screen.x - edge - ds.x/2),
			randf_range(edge + ds.y/2, screen.y - edge - ds.y/2)
		)
	duck_state = DuckState.WALK
	print("[DuckPet] walk -> ", walk_target)

func _start_poop() -> void:
	duck_state = DuckState.POOP
	poop_anim_t = 0.5
	print("[DuckPet] poop start")

func _apply_duck_position() -> void:
	if duck_win:
		duck_win.position = Vector2i(int(duck_pos.x - DuckConfig.duck_size().x/2), int(duck_pos.y - DuckConfig.duck_size().y/2))

# ---------- 鸭子窗口 ----------
func _setup_duck_window() -> void:
	duck_win = Window.new()
	duck_win.borderless = true
	duck_win.transparent = true
	duck_win.initial_position = Window.WINDOW_INITIAL_POSITION_ABSOLUTE
	duck_win.position = Vector2i(int(duck_pos.x - DuckConfig.duck_size().x/2), int(duck_pos.y - DuckConfig.duck_size().y/2))
	duck_win.size = DuckConfig.duck_size()
	get_tree().root.add_child(duck_win)

	var center := Vector2(DuckConfig.duck_size().x / 2.0, DuckConfig.duck_size().y / 2.0)
	# 脚层在下，身体层在上（三层同尺寸透明画布，中心对齐即精确叠合）
	foot_l_sprite = Sprite2D.new()
	foot_l_sprite.texture = duck_foot_l_tex
	foot_l_sprite.position = center
	foot_l_sprite.centered = true
	foot_l_sprite.scale = Vector2.ONE * DuckConfig.ui_scale
	duck_win.add_child(foot_l_sprite)

	foot_r_sprite = Sprite2D.new()
	foot_r_sprite.texture = duck_foot_r_tex
	foot_r_sprite.position = center
	foot_r_sprite.centered = true
	foot_r_sprite.scale = Vector2.ONE * DuckConfig.ui_scale
	duck_win.add_child(foot_r_sprite)

	duck_sprite = Sprite2D.new()
	duck_sprite.texture = duck_texture
	duck_sprite.position = center
	duck_sprite.centered = true
	duck_sprite.scale = Vector2.ONE * DuckConfig.ui_scale
	duck_win.add_child(duck_sprite)

	_set_window_region(duck_win, DuckConfig.duck_size())
	# 等两帧让窗口布局完成，再设穿透区域
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(duck_win):
		_set_window_region(duck_win, DuckConfig.duck_size())
	print("[DuckPet] duck window ready id=", duck_win.get_window_id())

func _set_window_region(w: Window, size: Vector2i) -> void:
	# 整窗鼠标穿透：不遮挡桌面，鼠标事件直接穿过窗口。
	# 拖拽/点击改用全局轮询 Input.is_mouse_button_pressed + DisplayServer.mouse_get_position，
	# 不依赖窗口事件分发，因此穿透与交互不冲突。
	var region := PackedVector2Array([
		Vector2(0, 0), Vector2(size.x, 0), Vector2(size.x, size.y), Vector2(0, size.y), Vector2(0, 0)
	])
	w.mouse_passthrough_polygon = region

# ---------- 拖拽鸭子 ----------
# 由鸭子子窗口转发的鼠标事件（参数是屏幕全局坐标）
func _on_duck_press(gp: Vector2) -> void:
	if paused:
		return
	# 只处理落在鸭子窗口矩形内的点击
	if duck_win == null or not is_instance_valid(duck_win):
		return
	var wp: Vector2i = duck_win.position
	var r := Rect2(wp.x, wp.y, DuckConfig.duck_size().x, DuckConfig.duck_size().y)
	if not r.has_point(gp):
		return
	if duck_state == DuckState.IDLE:
		# 触发被抓挣扎动画（双脚摆动）+ 叫声
		struggle_t = 0.5
		if audio_player and not muted:
			audio_player.play()
		duck_state = DuckState.DRAGGING
		drag_offset = duck_pos - gp
		print("[DuckPet] drag start, quack played")

func _on_duck_motion(gp: Vector2) -> void:
	if paused:
		return
	if duck_state == DuckState.DRAGGING:
		duck_pos = gp + drag_offset
		_clamp_duck_pos()
		_apply_duck_position()

func _on_duck_release(gp: Vector2) -> void:
	if duck_state == DuckState.DRAGGING:
		duck_state = DuckState.IDLE
		print("[DuckPet] drag end")

func _clamp_duck_pos() -> void:
	var screen := DisplayServer.screen_get_size()
	var ds: Vector2i = DuckConfig.duck_size()
	var edge: float = DuckConfig.s(DuckConfig.EDGE_MARGIN)
	duck_pos.x = clampf(duck_pos.x, edge + ds.x/2, screen.x - edge - ds.x/2)
	duck_pos.y = clampf(duck_pos.y, edge + ds.y/2, screen.y - edge - ds.y/2)

# 便便被清理移除后：复位鸭子身体缩放（沿用旧逻辑）
func _on_poop_removed() -> void:
	if duck_sprite:
		duck_sprite.scale = Vector2.ONE * DuckConfig.ui_scale
