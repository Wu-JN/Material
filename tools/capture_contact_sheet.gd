extends SceneTree

## Vulkan 多帧关键帧联系表截取工具（纯 Godot 实现，零外部依赖）
## 注意：必须在真实渲染模式下运行（禁止 --headless），推荐通过 tools/render_sheet.ps1 调用。
## 示例：
##   godot --path . --fixed-fps 30 --script res://tools/capture_contact_sheet.gd -- \
##     --scene res://common/arena/vfx_arena.tscn --trigger-frame 2 --trigger-method demo_cast_fireball \
##     --out records/arena/fireball.png --duration 1.6 --frames 8 --zoom 2

const FONT_3X5: Dictionary = {
	"0": ["111", "101", "101", "101", "111"],
	"1": ["010", "110", "010", "010", "111"],
	"2": ["111", "001", "111", "100", "111"],
	"3": ["111", "001", "111", "001", "111"],
	"4": ["101", "101", "111", "001", "001"],
	"5": ["111", "100", "111", "001", "111"],
	"6": ["111", "100", "111", "101", "111"],
	"7": ["111", "001", "001", "010", "010"],
	"8": ["111", "101", "111", "101", "111"],
	"9": ["111", "101", "111", "001", "111"],
	"A": ["010", "101", "111", "101", "101"],
	"B": ["110", "101", "110", "101", "110"],
	"C": ["111", "100", "100", "100", "111"],
	"D": ["110", "101", "101", "101", "110"],
	"E": ["111", "100", "110", "100", "111"],
	"F": ["111", "100", "110", "100", "100"],
	"G": ["111", "100", "101", "101", "111"],
	"H": ["101", "101", "111", "101", "101"],
	"I": ["111", "010", "010", "010", "111"],
	"J": ["001", "001", "001", "101", "111"],
	"K": ["101", "101", "110", "101", "101"],
	"L": ["100", "100", "100", "100", "111"],
	"M": ["101", "111", "111", "101", "101"],
	"N": ["110", "101", "101", "101", "101"],
	"O": ["111", "101", "101", "101", "111"],
	"P": ["111", "101", "111", "100", "100"],
	"Q": ["111", "101", "101", "111", "001"],
	"R": ["111", "101", "110", "101", "101"],
	"S": ["111", "100", "111", "001", "111"],
	"T": ["111", "010", "010", "010", "010"],
	"U": ["101", "101", "101", "101", "111"],
	"V": ["101", "101", "101", "101", "010"],
	"W": ["101", "101", "111", "111", "101"],
	"X": ["101", "101", "010", "101", "101"],
	"Y": ["101", "101", "010", "010", "010"],
	"Z": ["111", "001", "010", "100", "111"],
	":": ["000", "010", "000", "010", "000"],
	".": ["000", "000", "000", "000", "010"],
	"-": ["000", "000", "111", "000", "000"],
	"_": ["000", "000", "000", "000", "111"],
	"/": ["001", "001", "010", "100", "100"],
	"#": ["101", "111", "101", "111", "101"],
	"@": ["111", "101", "111", "100", "111"],
	" ": ["000", "000", "000", "000", "000"],
}

var _scene_path: String = ""
var _out_path: String = "records/contact.png"
var _fps: int = 30
var _duration: float = 2.0
var _frame_count: int = 12
var _explicit_times: Array[float] = []
var _zoom: int = 2
var _cols: int = 4
var _has_crop: bool = false
var _crop_rect: Rect2i = Rect2i()
var _warmup: int = 2
var _trigger_frame: int = -1
var _trigger_method: String = ""
var _dump_frames: bool = false

var _scene_node: Node = null
var _raw_tick: int = 0
var _sim_tick: int = 0
var _started: bool = false
var _sample_ticks: Array[int] = []
var _next_sample_idx: int = 0
var _captures: Array[Dictionary] = []
var _max_tick: int = 600
var _done: bool = false


func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("capture_contact_sheet.gd requires Vulkan rendering (do not pass --headless).")
		quit(1)
		return
	_parse_args()
	if _scene_path.is_empty():
		printerr("Missing required argument: --scene res://path/to/scene.tscn")
		quit(1)
		return
	_build_sample_ticks()
	call_deferred("_start_capture")


func _parse_args() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var i: int = 0
	while i < args.size():
		var a: String = args[i]
		match a:
			"--scene":
				i += 1
				if i < args.size():
					_scene_path = args[i]
			"--out":
				i += 1
				if i < args.size():
					_out_path = args[i]
			"--fps":
				i += 1
				if i < args.size():
					_fps = maxi(1, int(args[i]))
			"--duration":
				i += 1
				if i < args.size():
					_duration = maxf(0.05, float(args[i]))
			"--frames":
				i += 1
				if i < args.size():
					_frame_count = maxi(1, int(args[i]))
			"--times":
				i += 1
				if i < args.size():
					_explicit_times.clear()
					for tok in args[i].split(",", false):
						_explicit_times.append(maxf(0.0, float(tok.strip_edges())))
			"--zoom":
				i += 1
				if i < args.size():
					_zoom = maxi(1, int(args[i]))
			"--cols":
				i += 1
				if i < args.size():
					_cols = maxi(1, int(args[i]))
			"--crop":
				i += 1
				if i < args.size():
					var parts: PackedStringArray = args[i].split(",", false)
					if parts.size() == 4:
						_crop_rect = Rect2i(int(parts[0]), int(parts[1]), maxi(1, int(parts[2])), maxi(1, int(parts[3])))
						_has_crop = true
			"--warmup":
				i += 1
				if i < args.size():
					_warmup = maxi(0, int(args[i]))
			"--trigger-frame":
				i += 1
				if i < args.size():
					_trigger_frame = int(args[i])
			"--trigger-method":
				i += 1
				if i < args.size():
					_trigger_method = args[i]
			"--dump-frames":
				_dump_frames = true
		i += 1


func _build_sample_ticks() -> void:
	_sample_ticks.clear()
	if not _explicit_times.is_empty():
		for t in _explicit_times:
			var tick: int = int(roundf(t * float(_fps)))
			if not _sample_ticks.has(tick):
				_sample_ticks.append(tick)
		_sample_ticks.sort()
	else:
		var total_ticks: int = maxi(1, int(roundf(_duration * float(_fps))))
		var n: int = maxi(1, _frame_count)
		if n == 1:
			_sample_ticks.append(0)
		else:
			for k in range(n):
				var tick: int = int(roundf(float(k) * float(total_ticks) / float(n - 1)))
				if not _sample_ticks.has(tick):
					_sample_ticks.append(tick)
	var last_tick: int = _sample_ticks[_sample_ticks.size() - 1]
	_max_tick = last_tick + _warmup + 30


func _start_capture() -> void:
	if not ResourceLoader.exists(_scene_path):
		printerr("Scene not found: ", _scene_path)
		quit(1)
		return
	var packed: PackedScene = load(_scene_path) as PackedScene
	if packed == null:
		printerr("Failed to load scene: ", _scene_path)
		quit(1)
		return
	_scene_node = packed.instantiate()
	root.add_child(_scene_node)
	current_scene = _scene_node
	RenderingServer.frame_post_draw.connect(_on_frame_post_draw)
	_started = true


func _on_frame_post_draw() -> void:
	if not _started or _done:
		return
	_raw_tick += 1
	if _raw_tick <= _warmup:
		return

	if _sim_tick == _trigger_frame and not _trigger_method.is_empty() and is_instance_valid(_scene_node):
		if _scene_node.has_method(_trigger_method):
			_scene_node.call(_trigger_method)

	while _next_sample_idx < _sample_ticks.size() and _sim_tick >= _sample_ticks[_next_sample_idx]:
		_grab_frame(_sample_ticks[_next_sample_idx])
		_next_sample_idx += 1

	_sim_tick += 1
	if _next_sample_idx >= _sample_ticks.size() or _raw_tick >= _max_tick:
		_finish()


func _grab_frame(tick: int) -> void:
	var vp_tex: ViewportTexture = root.get_texture()
	if vp_tex == null:
		return
	var img: Image = vp_tex.get_image()
	if img == null or img.is_empty():
		return
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	if _has_crop:
		var bounds: Rect2i = Rect2i(0, 0, img.get_width(), img.get_height())
		var clipped: Rect2i = _crop_rect.intersection(bounds)
		if clipped.size.x > 0 and clipped.size.y > 0:
			img = img.get_region(clipped)
	if _zoom > 1:
		img.resize(img.get_width() * _zoom, img.get_height() * _zoom, Image.INTERPOLATE_NEAREST)
	_captures.append({
		"img": img,
		"tick": tick,
		"time": float(tick) / float(_fps),
	})


func _finish() -> void:
	_done = true
	if RenderingServer.frame_post_draw.is_connected(_on_frame_post_draw):
		RenderingServer.frame_post_draw.disconnect(_on_frame_post_draw)
	if _captures.is_empty():
		printerr("No frames captured.")
		quit(1)
		return

	var out_abs: String = _out_path if _out_path.is_absolute_path() else ProjectSettings.globalize_path("res://").path_join(_out_path)
	var out_dir: String = out_abs.get_base_dir()
	DirAccess.make_dir_recursive_absolute(out_dir)

	if _dump_frames:
		for i in range(_captures.size()):
			var entry: Dictionary = _captures[i]
			var f_img: Image = entry["img"] as Image
			f_img.save_png(out_dir.path_join("frame_%03d.png" % i))

	var first_img: Image = (_captures[0]["img"] as Image)
	var cw: int = first_img.get_width()
	var ch: int = first_img.get_height()
	var cols: int = mini(_cols, _captures.size())
	var rows: int = ceili(float(_captures.size()) / float(cols))
	var pad: int = 8
	var label_h: int = 14
	var head_h: int = 24
	var sheet_w: int = pad + cols * (cw + pad)
	var sheet_h: int = head_h + rows * (ch + label_h + pad) + pad

	var sheet: Image = Image.create_empty(sheet_w, sheet_h, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("#0c0b10"))

	var title: String = "%s  %dx%d  %dF @%dFPS" % [
		_scene_path.get_base_dir().get_file().to_upper(),
		cw / _zoom,
		ch / _zoom,
		_captures.size(),
		_fps,
	]
	_draw_pixel_text(sheet, title, pad, 7, 2, Color("#d8d4e6"))

	for i in range(_captures.size()):
		var entry: Dictionary = _captures[i]
		var f_img: Image = entry["img"] as Image
		var cx: int = pad + (i % cols) * (cw + pad)
		var cy: int = head_h + int(floorf(float(i) / float(cols))) * (ch + label_h + pad)
		var lbl: String = "#%02d %.2fS" % [int(entry["tick"]), float(entry["time"])]
		_draw_pixel_text(sheet, lbl, cx, cy, 2, Color("#9890b0"))
		sheet.blit_rect(f_img, Rect2i(0, 0, mini(cw, f_img.get_width()), mini(ch, f_img.get_height())), Vector2i(cx, cy + label_h))

	var err: Error = sheet.save_png(out_abs)
	if err != OK:
		printerr("Failed to save contact sheet: ", out_abs, " err=", err)
		quit(1)
		return
	print("CONTACT_SHEET_SAVED: ", out_abs)
	quit(0)


static func _draw_pixel_text(img: Image, text: String, x0: int, y0: int, scale_px: int, col: Color) -> void:
	var upper: String = text.to_upper()
	var cursor_x: int = x0
	var img_w: int = img.get_width()
	var img_h: int = img.get_height()
	for i in range(upper.length()):
		var ch: String = upper.substr(i, 1)
		var glyph: Array = FONT_3X5[ch] as Array if FONT_3X5.has(ch) else FONT_3X5[" "] as Array
		for gy in range(glyph.size()):
			var row_str: String = String(glyph[gy])
			for gx in range(row_str.length()):
				if row_str.substr(gx, 1) == "1":
					var px: int = cursor_x + gx * scale_px
					var py: int = y0 + gy * scale_px
					var rw: int = mini(scale_px, img_w - px)
					var rh: int = mini(scale_px, img_h - py)
					if px >= 0 and py >= 0 and rw > 0 and rh > 0:
						img.fill_rect(Rect2i(px, py, rw, rh), col)
		cursor_x += 4 * scale_px
