class_name ForgingSparkVisual
extends Node2D

## 供 VFXPool 对象池协议兼容
signal pool_finished(node: Node)

const IMPACT_HELPER := preload("./great_fireball_impact.gd")
const DEFAULT_PALETTE_RES := preload("res://common/palettes/palette_fire.tres")

@export var default_palette: VfxPalette = DEFAULT_PALETTE_RES
## 线性拖尾保留时长（秒）：0.24s 在高速迸溅下约形成 35~60px 的锋利轨迹
@export var trail_duration: float = 0.24
@export var max_trail_points: int = 28

@onready var spark_light_overlay: Node2D = $SparkLightOverlay

var _trail_points: PackedVector2Array = PackedVector2Array()
var _trail_ages: PackedFloat32Array = PackedFloat32Array()
var _life_ratio: float = 0.0
var _effective_dur: float = 0.24
var _bounce_pos: Vector2 = Vector2.ZERO
var _bounce_flash_timer: float = 0.0
var _flicker_accum: float = 0.0
var _flicker_on: bool = true

var _col_core: Color = Color.WHITE
var _col_high: Color = Color.WHITE
var _col_mid: Color = Color.WHITE
var _col_low: Color = Color.WHITE
var _light_mat: ShaderMaterial = null
var _light_scale: float = 1.0


func _ready() -> void:
	z_index = VfxSpace.Z_AIRBORNE
	if is_instance_valid(spark_light_overlay):
		if spark_light_overlay.material is ShaderMaterial:
			_light_mat = spark_light_overlay.material.duplicate() as ShaderMaterial
			_light_mat.set_meta(VfxPalette.META_MAT_UNIQUE, true)
			spark_light_overlay.material = _light_mat
		if not spark_light_overlay.draw.is_connected(_draw_light_overlay):
			spark_light_overlay.draw.connect(_draw_light_overlay)
	apply_palette(null)


## 数据驱动换肤入口（null 安全：回退 default_palette 防止对象池复用串色）
func apply_palette(palette: VfxPalette, light_scale: float = 1.0) -> void:
	_light_scale = maxf(light_scale, 0.0)
	var eff: VfxPalette = palette if palette != null else default_palette
	var bands: PackedColorArray = IMPACT_HELPER.sample_palette_bands(eff, 5)
	_col_low = bands[1]
	_col_mid = bands[2]
	_col_high = bands[3]
	_col_core = bands[4]

	if _light_mat != null and eff != null:
		_light_mat.set_shader_parameter(&"light_strength", eff.light_energy * 0.55 * _light_scale)
		_light_mat.set_shader_parameter(&"hdr_scale", clampf(eff.glow_intensity * 0.65, 0.4, 1.75))
		_light_mat.set_shader_parameter(&"quantize_steps", 4.0)


func activate_from_pool(data: Dictionary) -> void:
	_trail_points.clear()
	_trail_ages.clear()
	_life_ratio = 0.0
	_effective_dur = trail_duration
	_bounce_pos = Vector2.ZERO
	_bounce_flash_timer = 0.0
	_flicker_accum = 0.0
	_flicker_on = true

	var ls: float = maxf(float(data["light_scale"]), 0.0) if data.has("light_scale") else 1.0
	var pal: VfxPalette = IMPACT_HELPER.resolve_palette_from_params(data, default_palette)
	apply_palette(pal, ls)

	global_position = Vector2.ZERO
	rotation = 0.0
	scale = Vector2.ONE
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT

	if data.has("position"):
		var init_pos: Vector2 = data["position"] as Vector2
		var init_vel: Vector2 = data.get("velocity", Vector2.ZERO) as Vector2
		update_spark(init_pos, init_vel, 0.0, 0.0)
	else:
		_request_redraw()


func deactivate_to_pool() -> void:
	_trail_points.clear()
	_trail_ages.clear()
	_life_ratio = 0.0
	_bounce_flash_timer = 0.0
	_flicker_accum = 0.0
	_flicker_on = true
	_light_scale = 1.0
	_request_redraw()
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED


func update_spark(world_pos: Vector2, vel: Vector2, life_ratio: float, delta: float) -> void:
	_life_ratio = clampf(life_ratio, 0.0, 1.0)
	_effective_dur = lerpf(trail_duration, 0.04, smoothstep(0.65, 1.0, _life_ratio))

	for i in range(_trail_ages.size()):
		_trail_ages[i] += delta

	if _trail_points.is_empty():
		if vel.length() > 20.0:
			_trail_points.append(world_pos - vel.normalized() * 8.0)
			_trail_ages.append(0.04)
		_trail_points.append(world_pos)
		_trail_ages.append(0.0)
	elif _trail_points[_trail_points.size() - 1].distance_squared_to(world_pos) >= 0.25:
		_trail_points.append(world_pos)
		_trail_ages.append(0.0)

	while _trail_points.size() > 2 and (_trail_ages[0] > _effective_dur or _trail_points.size() > max_trail_points):
		_trail_points.remove_at(0)
		_trail_ages.remove_at(0)

	if _bounce_flash_timer > 0.0:
		_bounce_flash_timer = maxf(_bounce_flash_timer - delta, 0.0)

	if _life_ratio >= 0.85:
		_flicker_accum += delta
		if _flicker_accum >= 0.04:
			_flicker_accum = 0.0
			_flicker_on = not _flicker_on
	else:
		_flicker_on = true

	_request_redraw()


func trigger_bounce_flash(world_pos: Vector2) -> void:
	_bounce_pos = world_pos
	_bounce_flash_timer = 0.06
	_trail_points.append(world_pos)
	_trail_ages.append(0.0)
	while _trail_points.size() > max_trail_points:
		_trail_points.remove_at(0)
		_trail_ages.remove_at(0)
	_request_redraw()


func _draw() -> void:
	# Color 层（普通 Mix）：硬像素线性拖尾与外层珠体
	if not _flicker_on or _trail_points.is_empty():
		return

	var count: int = _trail_points.size()
	var dur: float = maxf(_effective_dur, 0.01)

	if count >= 2:
		for i in range(count - 1):
			var seg_age: float = (_trail_ages[i] + _trail_ages[i + 1]) * 0.5
			var age_t: float = clampf(1.0 - seg_age / dur, 0.0, 1.0)
			if age_t <= 0.0:
				continue
			if age_t < 0.12 and (i % 2 == 0):
				continue

			var p0: Vector2 = to_local(_trail_points[i]).round()
			var p1: Vector2 = to_local(_trail_points[i + 1]).round()
			var col: Color = _col_low
			var width: float = 1.0

			if _life_ratio < 0.55:
				if age_t >= 0.72:
					col = _col_core
					width = 2.0
				elif age_t >= 0.42:
					col = _col_high
					width = 2.0
				elif age_t >= 0.18:
					col = _col_mid
					width = 1.0
			elif _life_ratio < 0.85:
				if age_t >= 0.62:
					col = _col_high
					width = 2.0
				elif age_t >= 0.28:
					col = _col_mid
					width = 1.0
			else:
				col = _col_mid if age_t >= 0.55 else _col_low

			draw_line(p0, p1, col, width, false)

	var head: Vector2 = to_local(_trail_points[count - 1]).round()
	if _life_ratio < 0.45:
		draw_rect(Rect2(head - Vector2(1.0, 1.0), Vector2(3.0, 3.0)), _col_high, true)
		draw_rect(Rect2(head, Vector2(2.0, 2.0)), _col_core, true)
	elif _life_ratio < 0.78:
		draw_rect(Rect2(head - Vector2(1.0, 1.0), Vector2(2.0, 2.0)), _col_mid, true)
		draw_rect(Rect2(head, Vector2(1.0, 1.0)), _col_high, true)
	else:
		draw_rect(Rect2(head, Vector2(1.0, 1.0)), _col_mid, true)


func _draw_light_overlay() -> void:
	# Light 层（blend_add / HDR）：仅绘制高温火头核心与 5x5 硬像素反弹星芒
	if not _flicker_on or _trail_points.is_empty():
		return

	var head: Vector2 = to_local(_trail_points[_trail_points.size() - 1]).round()
	if _life_ratio < 0.45:
		spark_light_overlay.draw_rect(Rect2(head - Vector2(1.0, 1.0), Vector2(3.0, 3.0)), _col_high, true)
		spark_light_overlay.draw_rect(Rect2(head, Vector2(2.0, 2.0)), _col_core, true)
	elif _life_ratio < 0.78:
		spark_light_overlay.draw_rect(Rect2(head, Vector2(1.0, 1.0)), _col_high, true)

	if _bounce_flash_timer > 0.0:
		var bp: Vector2 = to_local(_bounce_pos).round()
		spark_light_overlay.draw_rect(Rect2(bp - Vector2(2.0, 0.0), Vector2(5.0, 1.0)), _col_high, true)
		spark_light_overlay.draw_rect(Rect2(bp - Vector2(0.0, 2.0), Vector2(1.0, 5.0)), _col_high, true)
		spark_light_overlay.draw_rect(Rect2(bp, Vector2(1.0, 1.0)), _col_core, true)


func _request_redraw() -> void:
	queue_redraw()
	if is_instance_valid(spark_light_overlay):
		spark_light_overlay.queue_redraw()
