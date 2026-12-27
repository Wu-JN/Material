class_name SpiritChainsVisual
extends Node2D

## 天罗锁链离屏防斜像素视觉表现层：涟漪门户、7 条锁链、尘土、火星与碎裂残片。

const DEFAULT_PALETTE: VfxPalette = preload("./spirit_chains_palette.tres")
const EMIT_FLAGS: int = GPUParticles2D.EMIT_FLAG_POSITION | GPUParticles2D.EMIT_FLAG_VELOCITY | GPUParticles2D.EMIT_FLAG_COLOR

@onready var ground_ripples_root: Node2D = $GroundRipples
@onready var impact_ripples_root: Node2D = $ImpactRipples
@onready var sky_ripples_root: Node2D = $SkyRipples
@onready var chains_root: Node2D = $ChainsRoot
@onready var dust_gp: GPUParticles2D = $SoftLayer/GroundDustParticles
@onready var imp_spark_gp: GPUParticles2D = $ColorLayer/ImpactSparkParticles
@onready var debris_gp: GPUParticles2D = $ColorLayer/ShatterDebrisParticles
@onready var shat_spark_gp: GPUParticles2D = $ColorLayer/ShatterSparkParticles
@onready var core_glow: ColorRect = $LightLayer/CenterCoreGlow
@onready var det_flash: ColorRect = $LightLayer/DetonationFlash
@onready var imp_spark_light: GPUParticles2D = $LightLayer/ImpactSparkLight
@onready var shat_spark_light: GPUParticles2D = $LightLayer/ShatterSparkLight

var _ground_ripples: Array[Dictionary] = []
var _impact_ripples: Array[Dictionary] = []
var _sky_ripples: Array[Dictionary] = []
var _chains: Array[ChainUnit] = []
var _specs: Array[Dictionary] = []
var _core_mat: ShaderMaterial = null
var _flash_mat: ShaderMaterial = null
var _pal: VfxPalette = DEFAULT_PALETTE
var _seed: int = 1
var _light_scale: float = 1.0
var _last_t: float = 0.0
var _shattered: bool = false
var _flash_t: float = -1.0
var _pulse_t: Array[float] = [-10.0, -10.0, -10.0, -10.0, -10.0, -10.0, -10.0]
var _imp_t: Array[float] = [-10.0, -10.0, -10.0, -10.0]

func _ready() -> void:
	_ground_ripples = _collect_ripples(ground_ripples_root, Vector2(64.0, 48.0), 0.0)
	_impact_ripples = _collect_ripples(impact_ripples_root, Vector2(40.0, 28.0), 1.0)
	_sky_ripples = _collect_ripples(sky_ripples_root, Vector2(40.0, 56.0), 0.0)
	for child in chains_root.get_children():
		if child is ChainUnit: _chains.append(child as ChainUnit)
	for gp in _all_gp():
		gp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; gp.use_fixed_seed = true
		if gp.process_material is ParticleProcessMaterial:
			var ppm: ParticleProcessMaterial = gp.process_material.duplicate() as ParticleProcessMaterial
			ppm.set_meta(VfxPalette.META_PPM_UNIQUE, true); gp.process_material = ppm
		if gp.material is ShaderMaterial:
			var sm: ShaderMaterial = gp.material.duplicate() as ShaderMaterial
			sm.set_meta(VfxPalette.META_MAT_UNIQUE, true); gp.material = sm
	_core_mat = _dup_mat(core_glow); _flash_mat = _dup_mat(det_flash)
	apply_palette(DEFAULT_PALETTE); deactivate_to_pool()

func activate_from_pool(data: Dictionary) -> void:
	global_position = data.get("position", Vector2.ZERO) as Vector2
	rotation = 0.0; scale = Vector2.ONE
	_seed = VFXSeed.resolve_seed(data, 1); _light_scale = maxf(0.0, float(data.get("light_scale", 1.0)))
	var raw_pal: Variant = data.get("palette", null)
	_pal = raw_pal as VfxPalette if raw_pal is VfxPalette else DEFAULT_PALETTE
	_shattered = false; _flash_t = -1.0; _last_t = 0.0
	_pulse_t.fill(-10.0); _imp_t.fill(-10.0)
	_specs = SpiritChainsLayout.build(_seed, global_position, bool(data.get("flip", false)))
	for i in range(mini(_chains.size(), _specs.size())):
		var s: Dictionary = _specs[i]; _chains[i].configure(s, _seed)
		if i < 3 and i < _ground_ripples.size():
			_place_rip(_ground_ripples[i], s["origin"] as Vector2, s["ellipse_radii"] as Vector2, 0.0, float(s["seed_offset"]))
		elif i >= 3 and (i - 3) < _sky_ripples.size():
			var si: int = i - 3
			_place_rip(_sky_ripples[si], s["origin"] as Vector2, s["ellipse_radii"] as Vector2, float(s["tilt_rad"]), float(s["seed_offset"]))
			if si < _impact_ripples.size():
				_place_rip(_impact_ripples[si], s["impact_pos"] as Vector2, Vector2(18.0, 9.0), 0.0, float(s["seed_offset"]) + 17.0)
	apply_palette(_pal); _reset_visuals()
	visible = true; process_mode = Node.PROCESS_MODE_INHERIT
	VFXSeed.apply_particle_seeds(self, _seed)
	dust_gp.restart(); dust_gp.emitting = false

func deactivate_to_pool() -> void:
	_reset_visuals(); _specs.clear(); _shattered = false; _flash_t = -1.0
	visible = false; process_mode = Node.PROCESS_MODE_DISABLED


func apply_palette(palette: VfxPalette) -> void:
	_pal = palette if palette != null else DEFAULT_PALETTE
	var steps: int = maxi(1, _pal.get_color_count())
	for c in _chains: c.apply_palette(_pal, _light_scale)
	for grp in [_ground_ripples, _impact_ripples, _sky_ripples]:
		for r in grp:
			for k in ["color_mat", "light_mat"]:
				var m: ShaderMaterial = r[k] as ShaderMaterial
				if m != null:
					_pal.apply_to_shader(m); m.set_shader_parameter(&"ramp_steps", steps)
					if k == "light_mat": m.set_shader_parameter(&"light_strength", _pal.light_energy * _light_scale)
	for gp in [dust_gp, imp_spark_gp, debris_gp, shat_spark_gp]:
		_pal.apply_to_particles(gp)
		if gp.material is ShaderMaterial: (gp.material as ShaderMaterial).set_shader_parameter(&"hdr_scale", 1.0)
	var pal_g: float = _pal.particle_gravity_y if _pal.override_particle_gravity else 0.0
	if debris_gp.process_material is ParticleProcessMaterial:
		(debris_gp.process_material as ParticleProcessMaterial).gravity = Vector3(0.0, 340.0 + pal_g * 0.25, 0.0)
	for gp in [imp_spark_light, shat_spark_light]:
		_pal.apply_to_particles(gp)
		if gp.material is ShaderMaterial: (gp.material as ShaderMaterial).set_shader_parameter(&"light_strength", _pal.light_energy * _light_scale * 0.65)
	for m in [_core_mat, _flash_mat]:
		if m != null:
			_pal.apply_to_shader(m)
			m.set_shader_parameter(&"ramp_steps", steps)
			m.set_shader_parameter(&"light_strength", _pal.light_energy * _light_scale * 0.55)


func sync_stage_state(elapsed: float, anim_time: float, _stage: int, overload_u: float, shatter_u: float) -> void:
	_last_t = elapsed
	var close_u: float = clampf((elapsed - 2.40) / 0.58, 0.0, 1.0)
	var close_m: float = 1.0 - close_u * close_u
	for i in range(mini(_chains.size(), _specs.size())):
		if _chains[i].update_chain(elapsed, anim_time, overload_u, shatter_u):
			trigger_chain_lock(i)
	for i in range(mini(_ground_ripples.size(), 3)):
		var ou: float = _ease_out(clampf((elapsed - (0.06 + float(i) * 0.10)) / 0.24, 0.0, 1.0)) * close_m
		_upd_rip(_ground_ripples[i], anim_time, ou, maxf(overload_u * 0.55, maxf(0.0, 1.0 - (elapsed - _pulse_t[i]) * 4.0)))
	for i in range(mini(_sky_ripples.size(), 4)):
		var lt: float = float(_specs[i + 3]["launch_time"]) if (i + 3) < _specs.size() else 0.7
		var ou: float = _ease_out(clampf((elapsed - (lt - 0.18)) / 0.20, 0.0, 1.0)) * close_m
		_upd_rip(_sky_ripples[i], anim_time, ou, maxf(overload_u * 0.55, maxf(0.0, 1.0 - (elapsed - _pulse_t[i + 3]) * 4.0)))
	for i in range(_impact_ripples.size()):
		var age: float = elapsed - _imp_t[i]
		var on: bool = _imp_t[i] >= 0.0 and age >= 0.0 and age <= 0.55
		_upd_rip(_impact_ripples[i], anim_time, clampf(age / 0.55, 0.0, 1.0) if on else 0.0, 1.0 - clampf(age / 0.55, 0.0, 1.0))
	dust_gp.emitting = elapsed >= 0.12 and elapsed < 2.35
	var c_fade: float = 1.0 - clampf((elapsed - 2.15) / 0.45, 0.0, 1.0)
	var c_e: float = _pal.light_energy * _light_scale * (0.16 + overload_u * 0.52) * c_fade if elapsed >= 0.45 else 0.0
	core_glow.visible = c_e > 0.01
	if core_glow.visible and _core_mat != null:
		_core_mat.set_shader_parameter(&"anim_time", anim_time)
		_core_mat.set_shader_parameter(&"open_progress", (0.45 + overload_u * 0.55) * c_fade)
		_core_mat.set_shader_parameter(&"pulse_boost", overload_u * 0.8)
		_core_mat.set_shader_parameter(&"light_strength", c_e)
	var fa: float = elapsed - _flash_t
	det_flash.visible = _flash_t >= 0.0 and fa >= 0.0 and fa < 0.22
	if det_flash.visible and _flash_mat != null:
		var ft: float = fa / 0.22
		_flash_mat.set_shader_parameter(&"anim_time", anim_time)
		_flash_mat.set_shader_parameter(&"open_progress", 0.55 + ft * 0.45)
		_flash_mat.set_shader_parameter(&"pulse_boost", 1.0 - ft)
		_flash_mat.set_shader_parameter(&"light_strength", _pal.light_energy * _light_scale * 1.45 * (1.0 - ft) * (1.0 - ft))


func trigger_chain_lock(chain_idx: int) -> void:
	if chain_idx < 0 or chain_idx >= _pulse_t.size(): return
	_pulse_t[chain_idx] = _last_t
	if chain_idx < 3 or chain_idx >= _specs.size(): return
	if chain_idx - 3 < _imp_t.size(): _imp_t[chain_idx - 3] = _last_t
	var pos: Vector2 = _specs[chain_idx]["impact_pos"] as Vector2
	var rng: RandomNumberGenerator = VFXSeed.create_rng(_seed, StringName("impact_%d" % chain_idx))
	for _i in range(10):
		var ang: float = rng.randf_range(-PI * 0.92, -PI * 0.08)
		var vel: Vector2 = Vector2.from_angle(ang) * rng.randf_range(42.0, 125.0)
		var xf: Transform2D = Transform2D(ang, pos)
		imp_spark_gp.emit_particle(xf, vel, Color.WHITE, Color.WHITE, EMIT_FLAGS)
		imp_spark_light.emit_particle(xf, vel, Color.WHITE, Color.WHITE, EMIT_FLAGS)

func trigger_shatter_burst() -> void:
	if _shattered: return
	_shattered = true; _flash_t = _last_t
	var rng: RandomNumberGenerator = VFXSeed.create_rng(_seed, &"shatter")
	for c in _chains:
		for dp in c.sample_shatter_points(rng, 11):
			var td: Vector2 = dp["tangent"] as Vector2
			var perp: Vector2 = Vector2(-td.y, td.x) * (1.0 if rng.randf() < 0.5 else -1.0)
			var vel: Vector2 = perp * rng.randf_range(38.0, 115.0) + Vector2(rng.randf_range(-25.0, 25.0), rng.randf_range(-105.0, -35.0))
			var s: float = rng.randf_range(0.75, 1.0)
			debris_gp.emit_particle(Transform2D(rng.randf_range(0.0, TAU), dp["pos"] as Vector2), vel, Color(s, s, s, 1.0), Color.WHITE, EMIT_FLAGS)
		for sp in c.sample_shatter_points(rng, 9):
			var ang: float = rng.randf_range(0.0, TAU)
			var vel: Vector2 = Vector2.from_angle(ang) * rng.randf_range(55.0, 185.0) + Vector2(0.0, -20.0)
			var xf: Transform2D = Transform2D(ang, sp["pos"] as Vector2)
			shat_spark_gp.emit_particle(xf, vel, Color.WHITE, Color.WHITE, EMIT_FLAGS)
			shat_spark_light.emit_particle(xf, vel, Color.WHITE, Color.WHITE, EMIT_FLAGS)

func get_active_line_point_count() -> int:
	var total: int = 0
	for c in _chains: total += c.get_total_line_points()
	return total

func _reset_visuals() -> void:
	for c in _chains: c.reset_clean()
	for grp in [_ground_ripples, _impact_ripples, _sky_ripples]:
		for r in grp: _upd_rip(r, 0.0, 0.0, 0.0)
	for gp in _all_gp():
		gp.restart()
		gp.emitting = false
	core_glow.visible = false
	det_flash.visible = false
	for m in [_core_mat, _flash_mat]:
		if m != null:
			m.set_shader_parameter(&"open_progress", 0.0)
			m.set_shader_parameter(&"light_strength", 0.0)

func _collect_ripples(root: Node2D, sz: Vector2, is_imp: float) -> Array[Dictionary]:
	var arr: Array[Dictionary] = []
	for ch in root.get_children():
		var cm: ShaderMaterial = _dup_mat(ch.get_node_or_null("ColorQuad") as CanvasItem)
		var lm: ShaderMaterial = _dup_mat(ch.get_node_or_null("LightQuad") as CanvasItem)
		for m in [cm, lm]:
			if m != null:
				m.set_shader_parameter(&"canvas_size", sz)
				m.set_shader_parameter(&"is_impact_ring", is_imp)
		arr.append({"node": ch as Node2D, "color_mat": cm, "light_mat": lm})
	return arr

func _set_rip_params(r: Dictionary, p: StringName, v: Variant) -> void:
	for k in ["color_mat", "light_mat"]:
		var m: ShaderMaterial = r[k] as ShaderMaterial
		if m != null: m.set_shader_parameter(p, v)

func _place_rip(r: Dictionary, pos: Vector2, radii: Vector2, tilt: float, seed_off: float) -> void:
	(r["node"] as Node2D).position = pos
	_set_rip_params(r, &"ellipse_radii", radii); _set_rip_params(r, &"tilt_rad", tilt); _set_rip_params(r, &"seed_offset", seed_off)

func _upd_rip(r: Dictionary, t: float, open_p: float, pulse: float) -> void:
	var n: Node2D = r["node"] as Node2D
	n.visible = open_p > 0.005
	if not n.visible: return
	_set_rip_params(r, &"anim_time", t); _set_rip_params(r, &"open_progress", open_p); _set_rip_params(r, &"pulse_boost", pulse)

func _all_gp() -> Array[GPUParticles2D]:
	return [dust_gp, imp_spark_gp, debris_gp, shat_spark_gp, imp_spark_light, shat_spark_light]

func _dup_mat(item: CanvasItem) -> ShaderMaterial:
	if item == null: return null
	item.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var m: ShaderMaterial = item.material.duplicate() as ShaderMaterial if item.material is ShaderMaterial else null
	if m != null: item.material = m
	return m

static func _ease_out(t: float) -> float:
	var inv: float = 1.0 - t; return 1.0 - inv * inv * inv
