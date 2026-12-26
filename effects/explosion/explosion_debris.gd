class_name ExplosionDebris
extends Node2D

## 纯视觉 2.5D 重力弹跳像素碎岩（运行于 PixelVFXLayer ColorLayer，零物理世界耦合）
## 配色与重力由 VfxPalette 驱动，轨迹由 VFXSeed 锁定帧级可复现。

const ROCK_COUNT: int = 58
const BASE_GRAVITY: float = 480.0
const GROUND_FRICTION: float = 0.72
const DEFAULT_PALETTE_RES: VfxPalette = preload("res://common/palettes/palette_fire.tres")

@export var default_palette: VfxPalette = DEFAULT_PALETTE_RES

var _positions: PackedVector2Array = PackedVector2Array()
var _velocities: PackedVector2Array = PackedVector2Array()
var _ground_ys: PackedFloat32Array = PackedFloat32Array()
var _ages: PackedFloat32Array = PackedFloat32Array()
var _lifetimes: PackedFloat32Array = PackedFloat32Array()
var _bounciness: PackedFloat32Array = PackedFloat32Array()
var _widths: PackedFloat32Array = PackedFloat32Array()
var _heights: PackedFloat32Array = PackedFloat32Array()
var _bounces_left: PackedInt32Array = PackedInt32Array()
var _color_ids: PackedInt32Array = PackedInt32Array()

var _body_colors: Array[Color] = [Color.BLACK, Color.DARK_GRAY, Color.GRAY]
var _ember_edge_color: Color = Color.WHITE
var _hot_edge_color: Color = Color.WHITE
var _effective_gravity: float = BASE_GRAVITY
var _speed_scale: float = 1.0
var _active: bool = false


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	apply_palette(default_palette)
	visible = false


func _process(delta: float) -> void:
	if not _active:
		return
	var dt: float = delta * _speed_scale
	if dt <= 0.0:
		return

	var alive_count: int = 0
	var count: int = _positions.size()
	for i: int in range(count):
		var age: float = _ages[i] + dt
		var life: float = _lifetimes[i]
		if age >= life:
			_ages[i] = life
			continue

		_ages[i] = age
		alive_count += 1

		var pos: Vector2 = _positions[i]
		var vel: Vector2 = _velocities[i]
		var g_y: float = _ground_ys[i]

		vel.y += _effective_gravity * dt
		pos += vel * dt

		if pos.y >= g_y:
			pos.y = g_y
			var bounces: int = _bounces_left[i]
			if bounces > 0 and vel.y > 28.0:
				vel.y = -vel.y * _bounciness[i]
				vel.x *= GROUND_FRICTION
				_bounces_left[i] = bounces - 1
			else:
				vel.y = 0.0
				vel.x *= maxf(0.0, 1.0 - 5.5 * dt)

		_positions[i] = pos
		_velocities[i] = vel

	if alive_count == 0:
		reset()
		return
	queue_redraw()


func _draw() -> void:
	if not _active:
		return

	var count: int = _positions.size()
	for i: int in range(count):
		var age: float = _ages[i]
		var life: float = _lifetimes[i]
		if age >= life:
			continue

		var remain_ratio: float = (life - age) / maxf(life, 0.01)
		# 寿命末期 22% 采用硬闪烁消隐，杜绝半透明渐变
		if remain_ratio < 0.22 and (int((life - age) * 28.0) % 2) == 0:
			continue

		var w: float = _widths[i]
		var h: float = _heights[i]
		var px: Vector2 = _positions[i].round()
		var body_pos: Vector2 = Vector2(px.x - floorf(w * 0.5), px.y - h)
		var is_hot_early: bool = age < life * 0.55
		var edge_col: Color = _hot_edge_color if age < life * 0.18 else _ember_edge_color
		if w <= 1.0 and h <= 1.0:
			var grain_col: Color = edge_col if age < life * 0.40 else _get_body_color(_color_ids[i])
			draw_rect(Rect2(body_pos, Vector2(1.0, 1.0)), grain_col, true)
		else:
			draw_rect(Rect2(body_pos, Vector2(w, h)), _get_body_color(_color_ids[i]), true)
			if is_hot_early:
				draw_rect(Rect2(body_pos, Vector2(w, 1.0)), edge_col, true)


## 数据驱动换肤（传 null 回退 default_palette）
func apply_palette(palette: VfxPalette) -> void:
	var effective: VfxPalette = palette if palette != null else (default_palette if default_palette != null else DEFAULT_PALETTE_RES)
	var c0: Color = effective.light_color.darkened(0.75)
	var c1: Color = effective.light_color.darkened(0.50)
	var c2: Color = effective.light_color.darkened(0.28)
	var rim_mid: Color = effective.light_color
	var rim_hot: Color = effective.light_color.lerp(Color.WHITE, 0.65)

	if effective.color_ramp != null and effective.color_ramp.gradient != null:
		var g: Gradient = effective.color_ramp.gradient
		c0 = g.sample(0.0).darkened(0.18)
		c1 = g.sample(0.22).darkened(0.25)
		c2 = g.sample(0.42).darkened(0.32)
		rim_mid = g.sample(0.68)
		rim_hot = g.sample(0.95)

	_body_colors = [
		Color(c0.r, c0.g, c0.b, 1.0),
		Color(c1.r, c1.g, c1.b, 1.0),
		Color(c2.r, c2.g, c2.b, 1.0),
	]
	var rim_gain: float = clampf(0.85 + maxf(effective.glow_intensity - 1.0, 0.0) * 0.45, 0.90, 1.55)
	_ember_edge_color = Color(rim_mid.r * rim_gain, rim_mid.g * rim_gain, rim_mid.b * rim_gain, 1.0)
	var hot_gain: float = clampf(1.0 + maxf(effective.glow_intensity - 1.0, 0.0) * 0.55, 1.0, 1.85)
	_hot_edge_color = Color(rim_hot.r * hot_gain, rim_hot.g * hot_gain, rim_hot.b * hot_gain, 1.0)

	if effective.override_particle_gravity:
		_effective_gravity = clampf(BASE_GRAVITY + effective.particle_gravity_y * 0.35, 360.0, 600.0)
	else:
		_effective_gravity = BASE_GRAVITY

	if _active:
		queue_redraw()


func set_speed_scale(new_speed: float) -> void:
	_speed_scale = maxf(0.0, new_speed)


## 在引爆首帧按确定性种子向四周高速扇形喷射像素碎岩
func trigger_burst(base_seed: int = 1) -> void:
	_clear_arrays()
	_positions.resize(ROCK_COUNT)
	_velocities.resize(ROCK_COUNT)
	_ground_ys.resize(ROCK_COUNT)
	_ages.resize(ROCK_COUNT)
	_lifetimes.resize(ROCK_COUNT)
	_bounciness.resize(ROCK_COUNT)
	_widths.resize(ROCK_COUNT)
	_heights.resize(ROCK_COUNT)
	_bounces_left.resize(ROCK_COUNT)
	_color_ids.resize(ROCK_COUNT)

	var rng: RandomNumberGenerator = VFXSeed.create_rng(base_seed, &"debris_rocks")
	for i: int in range(ROCK_COUNT):
		var spawn_x: float = rng.randf_range(-18.0, 18.0)
		var spawn_y: float = rng.randf_range(-8.0, 4.0)
		_positions[i] = Vector2(spawn_x, spawn_y)
		_velocities[i] = Vector2(rng.randf_range(-195.0, 195.0), rng.randf_range(-280.0, -85.0))
		_ground_ys[i] = rng.randf_range(-6.0, 30.0)
		_ages[i] = 0.0
		_lifetimes[i] = rng.randf_range(0.95, 1.85)
		_bounciness[i] = rng.randf_range(0.38, 0.58)
		var size_roll: float = rng.randf()
		if size_roll < 0.45:
			_widths[i] = 1.0
			_heights[i] = 1.0
		elif size_roll < 0.75:
			_widths[i] = 2.0
			_heights[i] = 1.0 if rng.randf() < 0.55 else 2.0
		else:
			_widths[i] = 3.0
			_heights[i] = 2.0
		_bounces_left[i] = rng.randi_range(2, 3)
		_color_ids[i] = rng.randi_range(0, 2)

	_active = true
	visible = true
	queue_redraw()


## 清空并隐藏（适配 VFXPool 复位）
func reset() -> void:
	_active = false
	_speed_scale = 1.0
	_clear_arrays()
	visible = false
	queue_redraw()


func _clear_arrays() -> void:
	_positions.clear()
	_velocities.clear()
	_ground_ys.clear()
	_ages.clear()
	_lifetimes.clear()
	_bounciness.clear()
	_widths.clear()
	_heights.clear()
	_bounces_left.clear()
	_color_ids.clear()


func _get_body_color(color_id: int) -> Color:
	return _body_colors[clampi(color_id, 0, _body_colors.size() - 1)]
