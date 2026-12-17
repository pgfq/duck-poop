extends Window

# 可视化控制面板：可见小窗口，含鸭子图标 + 可视化按钮，点击直接控制桌宠
# 通过 handler 回调主控制器的方法

var handler: Node = null

var btn_pause: Button
var btn_fast: Button
var btn_volume: Button
var btn_fence: Button
var btn_quit: Button
var status_label: Label

func _init() -> void:
	title = "duck-poop · 控制台"
	borderless = false
	transparent = false
	initial_position = Window.WINDOW_INITIAL_POSITION_ABSOLUTE

func setup(h: Node, screen: Vector2i) -> void:
	handler = h
	size = Vector2i(210, 340)
	# 放屏幕右上角（y 给足标题栏空间，避免标题栏超出屏幕）
	position = Vector2i(screen.x - size.x - 8, 40)
	var panel_color := Color(0.16, 0.19, 0.24, 1.0)

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 6)
	add_child(root)

	# 背景底色（用 PanelContainer 包住内容）
	var bg := ColorRect.new()
	bg.color = panel_color
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	move_child(bg, 0)  # 放到最底层

	# 标题文字
	var title_lbl := Label.new()
	title_lbl.text = "duck-poop"
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override("font_size", 15)
	root.add_child(title_lbl)

	# 鸭子图标
	var icon := TextureRect.new()
	icon.texture = load("res://assets/duck_final_s.png")
	icon.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	icon.custom_minimum_size = Vector2(90, 112)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	root.add_child(icon)

	status_label = Label.new()
	status_label.text = "状态：正常"
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.add_theme_font_size_override("font_size", 11)
	root.add_child(status_label)

	btn_pause = _make_button("暂停")
	btn_pause.pressed.connect(_on_pause)
	root.add_child(btn_pause)

	btn_fast = _make_button("加速：关 (拉屎/生蛆=1分钟)")
	btn_fast.pressed.connect(_on_fast)
	root.add_child(btn_fast)

	btn_volume = _make_button("静音：关")
	btn_volume.pressed.connect(_on_volume)
	root.add_child(btn_volume)

	btn_fence = _make_button("框选拉屎范围")
	btn_fence.pressed.connect(_on_fence)
	root.add_child(btn_fence)

	btn_quit = _make_button("退出")
	btn_quit.pressed.connect(_on_quit)
	root.add_child(btn_quit)

	_refresh()
	print("[DuckPet] control panel ready")

func _make_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 30)
	return b

func _refresh() -> void:
	if handler == null:
		return
	btn_pause.text = "继续" if handler.paused else "暂停"
	btn_fast.text = "加速：开 (拉屎/生蛆=1分钟)" if handler.fast_mode else "加速：关"
	btn_volume.text = "静音：开" if handler.muted else "静音：关"
	var fence: FenceArea = handler.get("fence") as FenceArea
	if fence != null:
		if fence.selecting:
			btn_fence.text = "取消框选（拖动鼠标）"
		elif fence.has_area:
			btn_fence.text = "清除围栏（已生效）"
		else:
			btn_fence.text = "框选拉屎范围"
	var status: String = "已暂停" if handler.paused else ("加速中" if handler.fast_mode else "正常")
	if fence != null and fence.has_area:
		status += " · 围栏开"
	status_label.text = "状态：" + status

func _on_pause() -> void:
	handler.call("toggle_pause")
	_refresh()

func _on_fast() -> void:
	handler.call("toggle_fast")
	_refresh()

func _on_volume() -> void:
	handler.call("toggle_volume")
	_refresh()

func _on_fence() -> void:
	handler.call("toggle_fence")
	_refresh()

func _on_quit() -> void:
	handler.call("quit_game")

# 窗口关闭请求：隐藏而非销毁
func _close_requested() -> void:
	hide()
