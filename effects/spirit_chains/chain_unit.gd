class_name ChainUnit
extends Node2D

## 单条锁链与矛头表现单元：双层 Line2D（Mix/Add）+ 矛头 ColorRect/LightSprite。

const SEGMENTS: int = 16
const LINK_PITCH_PX: float = 12.0

@onready var chain_color_line: Line2D = $ChainColorLine
@onready var chain_light_line: Line2D = $ChainLightLine
@onready var spear_anchor: Node2D = $SpearAnchor
@onready var spear_color_rect: ColorRect = $SpearAnchor/SpearColorRect
@onready var spear_light_rect: ColorRect = $SpearAnchor/SpearLightRect

var _color_mat: ShaderMaterial = null
var _light_mat: ShaderMaterial = null
var _spear_mat: ShaderMaterial = null
var _spear_light_mat: ShaderMaterial = null
var _origin: Vector2 = Vector2.ZERO
var _end_pos: Vector2 = Vector2.RIGHT * 64.0
var _launch_time: float = 0.0
var _lock_time: float = 0.12
var _extend_duration: float = 0.12
var _width: float = 9.0
var _depth_shade: float = 1.0
var _is_front: bool = true
var _phase: float = 0.0
var _seed_offset: float = 0.0
var _locked: bool = false
var _light_scale: float = 1.0
var _pal_energy: float = 1.35
var _pts: PackedVector2Array = PackedVector2Array()


func _ready() -> void:
	_color_mat = _dup_mat(chain_color_line)
	_light_mat = _dup_mat(chain_light_line)
	_spear_mat = _dup_mat(spear_color_rect)
	_spear_light_mat = _dup_mat(spear_light_rect)
	for line in [chain_color_line, chain_light_line]:
		line.texture_mode = Line2D.LINE_TEXTURE_STRETCH
		line.antialiased = false
		line.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		line.joint_mode = Line2D.LINE_JOINT_SHARP
		line.begin_cap_mode = Line2D.LINE_CAP_NONE; line.end_cap_mode = Line2D.LINE_CAP_NONE
	spear_color_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spear_light_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if _spear_mat != null: _spear_mat.set_shader_parameter(&"canvas_size", Vector2(16.0, 10.0))
	if _spear_light_mat != null:
		_spear_light_mat.set_shader_parameter(&"canvas_size", Vector2(10.0, 10.0))
		_spear_light_mat.set_shader_parameter(&"ellipse_radii", Vector2(4.0, 4.0))
		_spear_light_mat.set_shader_parameter(&"is_impact_ring", 2.0)
	reset_clean()


## 注入单链布局与层级参数
func configure(spec: Dictionary, _base_seed: int) -> void:
	_origin = spec.get("origin", Vector2.ZERO) as Vector2
	_end_pos = spec.get("end_pos", Vector2.RIGHT * 64.0) as Vector2
	_launch_time = float(spec.get("launch_time", 0.45))
	_lock_time = float(spec.get("lock_time", 0.56))
	_extend_duration = maxf(0.01, float(spec.get("extend_duration", 0.11)))
	_is_front = bool(spec.get("is_front", true))
	_width = float(spec.get("width", 9.0 if _is_front else 7.0))
	_depth_shade = float(spec.get("depth_shade", 1.0 if _is_front else 0.62))
	_phase = float(spec.get("phase", 0.0))
	_seed_offset = float(spec.get("seed_offset", 0.0))
	_locked = false
	chain_color_line.width = _width
	chain_light_line.width = _width
	var base_z: int = VfxSpace.Z_AIRBORNE + 2 if _is_front else VfxSpace.Z_ENTITY_YSORT + 1
	chain_color_line.z_index = base_z
	chain_light_line.z_index = base_z + 1
	spear_anchor.z_index = base_z
	spear_light_rect.z_index = 1
	_set_both(&"chain_width_px", _width); _set_both(&"link_pitch_px", LINK_PITCH_PX)
	_set_both(&"depth_shade", _depth_shade); _set_both(&"seed_offset", _seed_offset)
	if _spear_mat != null:
		_spear_mat.set_shader_parameter(&"depth_shade", _depth_shade)
		_spear_mat.set_shader_parameter(&"seed_offset", _seed_offset)


## 按显式时钟更新锁链形态与着色器参数；恰好越过 lock_time 的帧返回 true
func update_chain(elapsed: float, anim_time: float, overload_u: float, shatter_u: float) -> bool:
	if elapsed < _launch_time:
		if visible:
			visible = false
			spear_anchor.visible = false
			chain_color_line.clear_points()
			chain_light_line.clear_points()
		return false
	visible = true
	var ext_u: float = clampf((elapsed - _launch_time) / _extend_duration, 0.0, 1.0)
	var locked_now: bool = not _locked and elapsed >= _lock_time
	if locked_now:
		_locked = true
	var dir: Vector2 = (_end_pos - _origin).normalized()
	var normal: Vector2 = Vector2(-dir.y, dir.x)
	var recoil: float = sin(clampf(shatter_u * 2.4, 0.0, 1.0) * PI * 0.5) * 4.5
	var tip: Vector2 = _origin.lerp(_end_pos, 1.0 - pow(1.0 - ext_u, 3.0)) - dir * (recoil * 0.35)
	var t_lock: float = maxf(0.0, elapsed - _lock_time)
	var tremor: float = lerpf(0.7, 2.2, overload_u) * clampf(overload_u * 4.0, 0.0, 1.0) if shatter_u <= 0.0 else 0.0
	_pts.resize(SEGMENTS + 1)
	var cur_len: float = 0.0
	for i in range(SEGMENTS + 1):
		var u: float = float(i) / float(SEGMENTS)
		var env: float = sin(u * PI)
		var w: float = env * (1.0 - ext_u) * 3.2 * sin(u * PI * 2.5 - anim_time * 28.0)
		if _locked:
			w += 5.5 * exp(-11.5 * t_lock) * sin(78.0 * t_lock + _phase) * env
		if tremor > 0.0:
			w += tremor * sin(92.0 * anim_time + _phase + u * TAU) * env
		if shatter_u > 0.0:
			w += sin(u * PI * 2.0 + _phase) * shatter_u * 3.0
		_pts[i] = _origin.lerp(tip, u) + normal * w
		if i > 0:
			cur_len += _pts[i].distance_to(_pts[i - 1])
	chain_color_line.points = _pts
	chain_light_line.points = _pts
	var tan_v: Vector2 = _pts[SEGMENTS] - _pts[SEGMENTS - 2]
	spear_anchor.visible = shatter_u < 0.72
	spear_anchor.position = _pts[SEGMENTS]
	spear_anchor.rotation = tan_v.angle() if tan_v.length_squared() > 0.001 else dir.angle()
	spear_light_rect.visible = shatter_u < 0.72
	_push_uniforms(anim_time, maxf(cur_len, 1.0), t_lock, overload_u, shatter_u)
	return locked_now


## 彻底清空顶点与动态 uniform
func reset_clean() -> void:
	_locked = false
	_pts.clear()
	chain_color_line.clear_points()
	chain_light_line.clear_points()
	spear_anchor.visible = false
	spear_light_rect.visible = false
	visible = false
	_set_both(&"anim_time", 0.0); _set_both(&"pulse_pos", -0.5); _set_both(&"pulse_intensity", 0.0)
	_set_both(&"overload_level", 0.0); _set_both(&"shatter_progress", 0.0)
	if _light_mat != null: _light_mat.set_shader_parameter(&"lock_flash", 0.0)
	if _spear_mat != null:
		_spear_mat.set_shader_parameter(&"overload_level", 0.0)
		_spear_mat.set_shader_parameter(&"shatter_progress", 0.0)
	if _spear_light_mat != null:
		_spear_light_mat.set_shader_parameter(&"open_progress", 0.0)
		_spear_light_mat.set_shader_parameter(&"light_strength", 0.0)


## 沿链身采样碎裂点（中心略密）
func sample_shatter_points(rng: RandomNumberGenerator, count: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var n: int = maxi(1, count)
	var fb_dir: Vector2 = (_end_pos - _origin).normalized()
	for i in range(n):
		var raw: float = (float(i) + rng.randf_range(0.15, 0.85)) / float(n)
		var u: float = clampf(0.5 + (raw - 0.5) * (0.85 + 0.15 * absf(raw - 0.5) * 2.0), 0.04, 0.96)
		var pos: Vector2 = _origin.lerp(_end_pos, u)
		var tan_dir: Vector2 = fb_dir
		if _pts.size() >= 2:
			var fi: float = u * float(_pts.size() - 1)
			var i0: int = clampi(int(floor(fi)), 0, _pts.size() - 2)
			pos = _pts[i0].lerp(_pts[i0 + 1], fi - float(i0))
			var seg: Vector2 = _pts[i0 + 1] - _pts[i0]
			if seg.length_squared() > 0.001:
				tan_dir = seg.normalized()
		out.append({"pos": pos, "tangent": tan_dir, "is_front": _is_front})
	return out


## 应用调色板到 4 个独立材质并保持 Mix/Add 分离
func apply_palette(palette: VfxPalette, light_scale: float) -> void:
	if palette == null:
		return
	_light_scale = maxf(0.0, light_scale)
	_pal_energy = palette.light_energy
	var steps: int = maxi(1, palette.get_color_count())
	for mat in [_color_mat, _light_mat, _spear_mat, _spear_light_mat]:
		if mat != null:
			palette.apply_to_shader(mat)
			mat.set_shader_parameter(&"ramp_steps", steps)
	if _light_mat != null:
		_light_mat.set_shader_parameter(&"light_strength", _pal_energy * _light_scale)
	if _spear_light_mat != null:
		_spear_light_mat.set_shader_parameter(&"light_strength", _pal_energy * _light_scale * 0.18)


func get_total_line_points() -> int:
	return chain_color_line.get_point_count() + chain_light_line.get_point_count()


func _push_uniforms(anim_time: float, safe_len: float, t_lock: float, overload_u: float, shatter_u: float) -> void:
	var lock_flash: float = exp(-12.0 * t_lock) if _locked else 0.0
	var pulse_pos: float = clampf(1.0 - t_lock * 2.8, -0.4, 1.2) if _locked else 0.85
	var pulse_int: float = maxf(0.0, 1.0 - t_lock * 1.4) if _locked else 0.85
	if _locked and overload_u > 0.0:
		pulse_pos = fposmod(anim_time * 1.8 + _phase * 0.16, 1.4) - 0.2
		pulse_int = maxf(pulse_int, 0.35 + overload_u * 0.65)
	_set_both(&"anim_time", anim_time); _set_both(&"chain_length_px", safe_len)
	_set_both(&"pulse_pos", pulse_pos); _set_both(&"pulse_intensity", pulse_int)
	_set_both(&"overload_level", overload_u); _set_both(&"shatter_progress", shatter_u)
	if _light_mat != null: _light_mat.set_shader_parameter(&"lock_flash", lock_flash)
	if _spear_mat != null:
		_spear_mat.set_shader_parameter(&"overload_level", overload_u)
		_spear_mat.set_shader_parameter(&"shatter_progress", shatter_u)
	if _spear_light_mat != null:
		var op: float = clampf(1.0 - shatter_u * 1.4, 0.0, 1.0)
		_spear_light_mat.set_shader_parameter(&"anim_time", anim_time)
		_spear_light_mat.set_shader_parameter(&"open_progress", op)
		_spear_light_mat.set_shader_parameter(&"pulse_boost", lock_flash * 0.7 + overload_u * 0.4)
		_spear_light_mat.set_shader_parameter(&"light_strength", maxf(0.0, _pal_energy * _light_scale * (0.18 + lock_flash * 0.55 + overload_u * 0.28) * op))


func _set_both(param: StringName, val: Variant) -> void:
	if _color_mat != null: _color_mat.set_shader_parameter(param, val)
	if _light_mat != null: _light_mat.set_shader_parameter(param, val)

func _dup_mat(item: CanvasItem) -> ShaderMaterial:
	var m: ShaderMaterial = item.material.duplicate() as ShaderMaterial if item.material is ShaderMaterial else null
	if m != null: item.material = m
	return m
