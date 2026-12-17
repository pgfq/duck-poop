class_name PoopSystem
extends RefCounted

# ============================================================
# 便便系统 —— 只干一件事：生成、生蛆、点击清理、移除所有便便
# 窗口创建/穿透/动画都在本类闭环，主控制器只负责调度
# ============================================================

signal poop_removed  # 一坨便便被完全清理掉

# 每坨: {window, sprite, maggots, born, cleaning, anim_t, shovel}
var poops: Array[Dictionary] = []

var _host: Node
var _poop_texture: Texture2D
var _maggot_texture: Texture2D
var _shovel_sound: AudioStream
var _audio_player: AudioStreamPlayer
var _demo_mode: bool = false
var _fast_mode: bool = false

func _init(host: Node, poop_texture: Texture2D) -> void:
	_host = host
	_poop_texture = poop_texture
	_maggot_texture = _make_maggot_texture()
	# 铲便便音效：走 Master 总线，自动受控制面板静音开关控制
	_shovel_sound = load("res://assets/shovel.mp3")
	_audio_player = AudioStreamPlayer.new()
	_audio_player.stream = _shovel_sound
	_audio_player.bus = "Master"
	_host.add_child(_audio_player)

# 由主控制器同步运行模式（生蛆延迟依赖此模式）
func configure_modes(demo: bool, fast: bool) -> void:
	_demo_mode = demo
	_fast_mode = fast

func count() -> int:
	return poops.size()

# ---------- 生成 ----------
func spawn(pos: Vector2) -> void:
	if poops.size() >= DuckConfig.POOP_MAX:
		return
	var w := Window.new()
	w.borderless = true
	w.transparent = true
	w.transparent_bg = true
	w.initial_position = Window.WINDOW_INITIAL_POSITION_ABSOLUTE
	var ps: Vector2i = DuckConfig.poop_size()
	w.position = Vector2i(int(pos.x - ps.x / 2), int(pos.y - ps.y / 2))
	w.size = ps
	w.visible = false  # 先隐藏：新建原生窗口首帧会露出系统蓝白背景，等内容渲染好再显示

	var sprite := Sprite2D.new()
	sprite.texture = _poop_texture
	sprite.position = Vector2(ps.x / 2.0, ps.y / 2.0)
	sprite.scale = Vector2.ONE * DuckConfig.ui_scale
	w.add_child(sprite)
	_host.get_tree().root.add_child(w)

	var data := {
		"window": w,
		"sprite": sprite,
		"born": Time.get_unix_time_from_system(),
		"maggots": [] as Array,
		"cleaning": false,
		"anim_t": 0.0,
		"shovel": null,
	}
	poops.append(data)
	_apply_passthrough(w)
	# 等两帧让 viewport 完成首次透明渲染，再显示窗口，彻底避开首帧白底
	await _host.get_tree().process_frame
	await _host.get_tree().process_frame
	if is_instance_valid(w):
		_apply_passthrough(w)
		w.visible = true
	print("[DuckPet] poop spawned total=", poops.size())

# ---------- 生蛆 ----------
func update_maggots() -> void:
	var now := Time.get_unix_time_from_system()
	for d in poops:
		var born: float = d["born"]
		var has: Array = d["maggots"]
		var maggot_delay: float = 12.0 if _demo_mode else (60.0 if _fast_mode else DuckConfig.MAGGOT_TIME)
		var ps: Vector2i = DuckConfig.poop_size()
		if now - born >= maggot_delay and has.is_empty():
			for i in range(3):
				var m := Sprite2D.new()
				m.texture = _maggot_texture
				m.scale = Vector2.ONE * DuckConfig.ui_scale
				m.position = Vector2(ps.x * 0.28 + i * (ps.x * 0.22), ps.y - DuckConfig.s(12.0))
				d["window"].add_child(m)
				has.append(m)
			d["maggots"] = has
			print("[DuckPet] maggots spawned")
		if not has.is_empty():
			for i in range(has.size()):
				var m: Sprite2D = has[i]
				m.position.x = ps.x * 0.28 + i * (ps.x * 0.22) + sin(now * 3.0 + i * 2.0) * DuckConfig.s(8.0)

# ---------- 点击清理 ----------
func try_press(gp: Vector2) -> void:
	for d in poops:
		if d["cleaning"]:
			continue
		var pw: Vector2i = d["window"].position
		var ps: Vector2i = DuckConfig.poop_size()
		var r := Rect2(pw.x, pw.y, ps.x, ps.y)
		if r.has_point(gp):
			_start_clean(d)
			return

func _start_clean(data: Dictionary) -> void:
	data["cleaning"] = true
	data["anim_t"] = DuckConfig.CLEAN_ANIM_TIME
	_spawn_shovel(data)
	if _audio_player:
		_audio_player.play()
	print("[DuckPet] clean by shovel + sfx")

func _spawn_shovel(data: Dictionary) -> void:
	var shovel := Sprite2D.new()
	var img := Image.create(40, 60, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(10, 40):
		for x in range(8, 32):
			img.set_pixel(x, y, Color(0.72, 0.74, 0.77, 1.0))
	for y in range(0, 22):
		for x in range(18, 23):
			img.set_pixel(x, y, Color(0.6, 0.4, 0.22, 1.0))
	shovel.texture = ImageTexture.create_from_image(img)
	shovel.scale = Vector2.ONE * DuckConfig.ui_scale
	shovel.position = Vector2(DuckConfig.poop_size().x / 2.0, -DuckConfig.s(30.0))
	data["window"].add_child(shovel)
	data["shovel"] = shovel

func update_clean_anims(delta: float) -> void:
	var to_remove: Array[Dictionary] = []
	for d in poops:
		if not d["cleaning"]:
			continue
		d["anim_t"] -= delta
		var t: float = 1.0 - maxf(d["anim_t"], 0.0) / DuckConfig.CLEAN_ANIM_TIME
		var shovel: Sprite2D = d["shovel"]
		if shovel:
			shovel.position.y = -DuckConfig.s(30.0) + DuckConfig.s(60.0) * sin(t * PI)
			var sprite: Sprite2D = d["sprite"]
			sprite.position.y = DuckConfig.poop_size().y / 2.0 + maxf(0.0, shovel.position.y - DuckConfig.s(10.0))
		if d["anim_t"] <= 0:
			to_remove.append(d)
	for d in to_remove:
		_remove(d)

func _remove(d: Dictionary) -> void:
	var w: Window = d["window"]
	if is_instance_valid(w):
		w.queue_free()
	poops.erase(d)
	print("[DuckPet] poop removed total=", poops.size())
	poop_removed.emit()

# ---------- 内部 ----------
func _apply_passthrough(w: Window) -> void:
	var region := PackedVector2Array([
		Vector2(0, 0), Vector2(w.size.x, 0), Vector2(w.size.x, w.size.y), Vector2(0, w.size.y), Vector2(0, 0)
	])
	w.mouse_passthrough_polygon = region

func _make_maggot_texture() -> Texture2D:
	var img := Image.create(12, 8, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for x in range(2, 10):
		for y in range(2, 6):
			var dx: float = float(x - 5) / 4.0
			var dy: float = float(y - 3) / 2.0
			if dx * dx + dy * dy <= 1.0:
				img.set_pixel(x, y, Color(0.94, 0.92, 0.84, 1.0))
	return ImageTexture.create_from_image(img)
