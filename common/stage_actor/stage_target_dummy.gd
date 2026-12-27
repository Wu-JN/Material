class_name StageTargetDummy
extends Area2D

## 公共预览舞台弹簧稻草靶标（Layer 3 = Enemy，供 common/arena/vfx_arena.tscn 复用调试）
## 注意：仅用于预览调试，正式导出到游戏工程时随 common/arena/ 一并剔除。

signal dummy_hit(push: float, skin: StringName)

const TW: int = 38
const TH: int = 52
const RW: int = 76
const RH: int = 60
const BASE_X: int = 38
const BASE_Y: int = 56

const TP_HEX: Dictionary = {
	"ink": "#0b0a1a",
	"wood": "#724c2e",
	"woodL": "#a0703a",
	"woodD": "#4e331f",
	"straw": "#d2aa55",
	"strawL": "#f0d98a",
	"burlapD": "#86643a",
	"burlap": "#b38b57",
	"burlapL": "#c9a26c",
	"red": "#9a2f3c",
	"redL": "#c4434f",
	"white": "#ffffff",
}

const SKIN_DEFS: Dictionary = {
	&"flash": [Color("#ffffff"), 1.0],
	&"char": [Color("#1a0c0e"), 0.72],
	&"ice": [Color("#a8e8ff"), 0.72],
	&"shadow": [Color("#3a1a70"), 0.50],
	&"holy": [Color("#fff4c0"), 0.50],
	&"red": [Color("#ff2040"), 0.45],
	&"shock": [Color("#8fd6ff"), 0.60],
	&"poison": [Color("#58c43a"), 0.50],
}

const STRAW_COLORS: Array[Color] = [
	Color("#f0d98a"),
	Color("#d2aa55"),
	Color("#d2aa55"),
	Color("#86643a"),
	Color("#86643a"),
]

static var _dummy_pixels: PackedColorArray = PackedColorArray()
static var _tp: Dictionary = {}

@export var seed_id: int = 5
@export var facing_left: bool = false
@export var speed_scale: float = 1.0

@onready var body_sprite: Sprite2D = $BodySprite

var _theta: float = 0.0
var _omega: float = 0.0
var _flash_t: float = 0.0
var _skin: StringName = &""
var _shiver_t: float = 0.0
var _clock: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _straw: Array[Dictionary] = []
var _img: Image = null
var _tex: ImageTexture = null
var _last_render_key: String = ""


func _ready() -> void:
	_ensure_dummy_bitmap()
	collision_layer = 4
	collision_mask = 0
	_rng.seed = VFXSeed.derive(seed_id, &"dummy_straw")
	_img = Image.create_empty(RW, RH, false, Image.FORMAT_RGBA8)
	_tex = ImageTexture.create_from_image(_img)
	body_sprite.texture = _tex
	body_sprite.centered = false
	body_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	body_sprite.offset = Vector2(-float(BASE_X), -float(BASE_Y))
	_redraw_dummy(true)


func _process(delta: float) -> void:
	var dt: float = delta * speed_scale
	if dt <= 0.0:
		return
	_clock += dt
	_omega += (-60.0 * _theta - 3.4 * _omega) * dt
	_theta = clampf(_theta + _omega * dt, -0.40, 0.42)
	if _flash_t > 0.0:
		_flash_t = maxf(0.0, _flash_t - dt)
	if _shiver_t > 0.0:
		_shiver_t = maxf(0.0, _shiver_t - dt)

	var straw_changed: bool = not _straw.is_empty()
	for i in range(_straw.size() - 1, -1, -1):
		var s: Dictionary = _straw[i]
		var age: float = float(s["age"]) + dt
		var life: float = float(s["life"])
		if age >= life:
			_straw.remove_at(i)
			continue
		var vy: float = float(s["vy"]) + 210.0 * dt
		var pos: Vector2 = (s["pos"] as Vector2) + Vector2(float(s["vx"]) * dt, vy * dt)
		var vx: float = float(s["vx"])
		if pos.y >= 0.0:
			pos.y = 0.0
			vx *= 0.2
			vy = 0.0
		s["age"] = age
		s["pos"] = pos
		s["vx"] = vx
		s["vy"] = vy

	_redraw_dummy(false)
	if straw_changed:
		queue_redraw()


func _draw() -> void:
	for s in _straw:
		var u: float = clampf(float(s["age"]) / maxf(0.01, float(s["life"])), 0.0, 0.999)
		var ci: int = mini(STRAW_COLORS.size() - 1, int(floorf(u * float(STRAW_COLORS.size()))))
		var p: Vector2 = (s["pos"] as Vector2).round()
		var w: float = 2.0 if bool(s["big"]) else 1.0
		draw_rect(Rect2(p.x, p.y - 1.0, w, 1.0), STRAW_COLORS[ci])


## 触发靶标受击反应（支持 push / straw / flash / skin / shiver / y）
func hit(params: Dictionary = {}) -> void:
	var push: float = float(params["push"]) if params.has("push") else 1.2
	var straw_count: int = int(params["straw"]) if params.has("straw") else 8
	var flash: float = float(params["flash"]) if params.has("flash") else 0.06
	var shiver: float = float(params["shiver"]) if params.has("shiver") else 0.08
	var hit_y: float = float(params["y"]) if params.has("y") else -26.0
	var dir_sign: float = -1.0 if facing_left else 1.0

	_omega += push * dir_sign
	_flash_t = maxf(_flash_t, flash)
	_shiver_t = maxf(_shiver_t, shiver)
	if params.has("skin"):
		_skin = StringName(String(params["skin"]))

	for _i in range(straw_count):
		var back: bool = _rng.randf() < 0.3
		var vx_raw: float = _rng.randf_range(-60.0, -5.0) if back else _rng.randf_range(10.0, 130.0)
		_straw.append({
			"pos": Vector2(_rng.randf_range(-3.0, 3.0), hit_y + _rng.randf_range(-3.0, 3.0)),
			"vx": vx_raw * dir_sign,
			"vy": _rng.randf_range(-120.0, -5.0),
			"age": 0.0,
			"life": _rng.randf_range(1.2, 2.2),
			"big": _rng.randf() < 0.5,
		})

	_redraw_dummy(false)
	queue_redraw()
	dummy_hit.emit(push, _skin)


## 直接消费 VFXHitCue 触发受击反馈
func apply_hit_cue(cue: VFXHitCue, override_skin: StringName = &"") -> void:
	if cue == null:
		return
	var target_skin: StringName = override_skin if override_skin != &"" else cue.skin
	var data: Dictionary = {
		"push": cue.push,
		"straw": maxi(6, int(roundf(absf(cue.push) * 6.0))),
		"flash": 0.06,
		"shiver": 0.08,
	}
	if target_skin != &"":
		data["skin"] = target_skin
	hit(data)


func clear_skin() -> void:
	_skin = &""
	_redraw_dummy(false)


func reset_dummy() -> void:
	_theta = 0.0
	_omega = 0.0
	_flash_t = 0.0
	_skin = &""
	_shiver_t = 0.0
	_clock = 0.0
	_straw.clear()
	_rng.seed = VFXSeed.derive(seed_id, &"dummy_straw")
	_redraw_dummy(true)
	queue_redraw()


func set_vfx_speed(new_speed: float) -> void:
	speed_scale = maxf(0.0, new_speed)


func get_hit_center_world() -> Vector2:
	return to_global(Vector2(0.0, -26.0))


func _redraw_dummy(force: bool) -> void:
	var tn: float = tan(_theta)
	var sv: int = (1 if (int(floorf(_clock * 30.0)) & 1) != 0 else -1) if _shiver_t > 0.0 else 0
	var active_skin: StringName = &"flash" if _flash_t > 0.0 else _skin
	var key: String = "%d|%d|%s|%d" % [int(roundf(tn * 100.0)), sv, String(active_skin), 1 if facing_left else 0]
	if not force and key == _last_render_key:
		return
	_last_render_key = key

	var has_skin: bool = SKIN_DEFS.has(active_skin)
	var skin_col: Color = Color.WHITE
	var skin_k: float = 0.0
	if has_skin:
		var def: Array = SKIN_DEFS[active_skin] as Array
		skin_col = def[0] as Color
		skin_k = float(def[1])

	_img.fill(Color(0.0, 0.0, 0.0, 0.0))
	for r in range(TH):
		var skew: int = int(roundf(float(TH - 1 - r) * tn * 0.8)) + sv
		var py: int = BASE_Y - TH + r
		if py < 0 or py >= RH:
			continue
		for xx in range(TW):
			var c: Color = _dummy_pixels[r * TW + xx]
			if c.a <= 0.0:
				continue
			var local_x: int = xx - 19 + skew
			var px: int = BASE_X + (-local_x - 1 if facing_left else local_x)
			if px >= 0 and px < RW:
				var out_c: Color = c.lerp(skin_col, skin_k) if has_skin else c
				out_c.a = 1.0
				_img.set_pixel(px, py, out_c)
	_tex.update(_img)


static func _ensure_dummy_bitmap() -> void:
	if not _dummy_pixels.is_empty():
		return
	for k in TP_HEX:
		_tp[k] = Color(String(TP_HEX[k]))
	_dummy_pixels.resize(TW * TH)
	_dummy_pixels.fill(Color(0.0, 0.0, 0.0, 0.0))

	var ink: Color = _tp["ink"] as Color
	var wood: Color = _tp["wood"] as Color
	var wood_l: Color = _tp["woodL"] as Color
	var wood_d: Color = _tp["woodD"] as Color
	var straw: Color = _tp["straw"] as Color
	var straw_l: Color = _tp["strawL"] as Color
	var burlap_d: Color = _tp["burlapD"] as Color
	var red: Color = _tp["red"] as Color
	var red_l: Color = _tp["redL"] as Color

	_drect(15, 38, 8, 14, ink)
	_drect(16, 34, 6, 18, wood)
	_drect(16, 34, 2, 18, wood_l)
	_drect(20, 34, 2, 18, wood_d)
	_drect(1, 18, 36, 1, ink)
	_drect(1, 23, 36, 1, ink)
	_drect(1, 19, 36, 4, wood)
	_drect(1, 19, 36, 1, wood_l)
	_drect(1, 22, 36, 1, wood_d)

	for side_pair in [[0, -1], [33, 1]]:
		var bx: int = int(side_pair[0])
		var s: int = int(side_pair[1])
		_drect(bx, 17, 5, 8, straw)
		for pt in [[2, 16, straw], [3, 15, straw_l], [1, 17, straw_l], [2, 25, straw], [1, 26, straw_l], [3, 25, burlap_d], [2, 19, straw_l], [3, 21, straw_l], [1, 22, burlap_d], [2, 23, straw_l]]:
			_dpx(bx + int(pt[0]), int(pt[1]), pt[2] as Color)
		_dpx(bx - 1 if s < 0 else bx + 5, 19, straw)
		_dpx(bx - 1 if s < 0 else bx + 5, 22, straw_l)

	_dsack(9, 17, 20, 24)
	for y in range(19, 36):
		for x in range(11, 27):
			var d: float = Vector2(float(x) - 18.5, float(y) - 27.0).length()
			if (d > 4.0 and d < 5.4) or d < 1.9:
				_dpx(x, y, red_l if x + y < 45 else red)

	for x in range(10, 28):
		_dpx(x, 36, wood_l if (x & 1) != 0 else straw)
		_dpx(x, 37, wood_d if (x & 1) != 0 else wood)
	for pt in [[11, 41, straw], [12, 42, straw_l], [14, 41, straw_l], [15, 42, straw], [23, 41, straw], [24, 42, straw_l], [26, 41, straw], [13, 43, straw], [25, 43, straw]]:
		_dpx(int(pt[0]), int(pt[1]), pt[2] as Color)

	_dsack(10, 1, 18, 16)
	for ex in [14, 23]:
		for d in range(-2, 3):
			_dpx(ex + d, 7 + d, ink)
			_dpx(ex - d, 7 + d, ink)
	for x in range(14, 24):
		_dpx(x, 12, ink if (x & 1) != 0 else burlap_d)
	for x in [15, 18, 21]:
		_dpx(x, 11, ink)
		_dpx(x, 13, ink)

	for x in range(12, 26):
		_dpx(x, 16, wood_l if (x & 1) != 0 else straw)
		_dpx(x, 17, wood if (x & 1) != 0 else wood_d)
	for pt in [[13, 0, straw], [15, 0, straw_l], [18, 0, straw], [21, 0, straw_l], [24, 0, straw], [9, 4, straw], [28, 6, straw], [8, 7, straw_l], [29, 3, straw_l]]:
		_dpx(int(pt[0]), int(pt[1]), pt[2] as Color)


static func _dpx(x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < TW and y < TH:
		_dummy_pixels[y * TW + x] = c


static func _drect(x: int, y: int, w: int, h: int, c: Color) -> void:
	for j in range(h):
		for i in range(w):
			_dpx(x + i, y + j, c)


static func _dsack(x: int, y: int, w: int, h: int) -> void:
	var ink: Color = _tp["ink"] as Color
	var burlap: Color = _tp["burlap"] as Color
	var burlap_d: Color = _tp["burlapD"] as Color
	var burlap_l: Color = _tp["burlapL"] as Color
	_drect(x + 1, y, w - 2, 1, ink)
	_drect(x + 1, y + h - 1, w - 2, 1, ink)
	_drect(x, y + 1, 1, h - 2, ink)
	_drect(x + w - 1, y + 1, 1, h - 2, ink)
	_drect(x + 1, y + 1, w - 2, h - 2, burlap)
	_drect(x + w - 4, y + 1, 3, h - 2, burlap_d)
	_drect(x + 1, y + h - 3, w - 2, 2, burlap_d)
	_drect(x + 1, y + 1, 1, h - 4, burlap_l)
	_drect(x + 1, y + 1, w - 6, 1, burlap_l)
	var j: int = y + 2
	while j < y + h - 2:
		var i: int = x + 3 + (j % 2)
		while i < x + w - 4:
			_dpx(i, j, burlap_d)
			i += 4
		j += 3
