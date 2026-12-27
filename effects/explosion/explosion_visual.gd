class_name ExplosionVisual
extends Node2D

## 爆裂魔法离屏纯视觉总控（挂载于 PixelVFXLayer.VFXRoot）
## ColorLayer (Mix 硬边烟火实体/32阶柔透余烟) + LightLayer (Add 裂缝火光与核心光柱/同种子 Light Twin)。
signal pool_finished(node: Node)

const DEFAULT_PALETTE_RES: VfxPalette = preload("res://common/palettes/palette_fire.tres")

@export var default_palette: VfxPalette = DEFAULT_PALETTE_RES

@onready var crater_decal: ColorRect = $ColorLayer/CraterPivot/CraterDecal
@onready var aftermath_smoke: GPUParticles2D = $ColorLayer/AftermathSmoke
@onready var mushroom_cloud_color: ColorRect = $ColorLayer/BlastBody/MushroomCloudColor
@onready var burst_sparks: GPUParticles2D = $ColorLayer/Particles/BurstSparks
@onready var debris_rocks: ExplosionDebris = $ColorLayer/Particles/DebrisRocks
@onready var falling_ash: GPUParticles2D = $ColorLayer/Particles/FallingAsh

@onready var crater_ember_light: ColorRect = $LightLayer/CraterLightPivot/CraterEmberLight
@onready var ground_circle_outer: ColorRect = $LightLayer/GroundMagicPivot/GroundCircleOuter
@onready var ground_circle_mid: ColorRect = $LightLayer/GroundMagicPivot/GroundCircleMid
@onready var ground_circle_inner: ColorRect = $LightLayer/GroundMagicPivot/GroundCircleInner
@onready var ground_shockwave: ColorRect = $LightLayer/GroundWavePivot/GroundShockwave
@onready var sky_circle_lower: ColorRect = $LightLayer/SkyMagicLowerPivot/SkyCircleLower
@onready var sky_circle_upper: ColorRect = $LightLayer/SkyMagicUpperPivot/SkyCircleUpper
@onready var mushroom_cloud_light: ColorRect = $LightLayer/BlastLightBody/MushroomCloudLight
@onready var rising_embers: GPUParticles2D = $LightLayer/Particles/RisingEmbers
@onready var suction_embers: GPUParticles2D = $LightLayer/Particles/SuctionEmbers
@onready var burst_sparks_light: GPUParticles2D = $LightLayer/Particles/BurstSparksLight
@onready var singularity_core: ColorRect = $LightLayer/SingularityCore

var _circle_rects: Array[ColorRect] = []
var _circle_mats: Array[ShaderMaterial] = []
var _circle_speeds: Array[float] = [0.65, -1.05, 1.45, -1.25, 1.85]
var _all_particles: Array[GPUParticles2D] = []

var _shockwave_mat: ShaderMaterial = null
var _cloud_mat: ShaderMaterial = null
var _cloud_light_mat: ShaderMaterial = null
var _crater_mat: ShaderMaterial = null
var _crater_light_mat: ShaderMaterial = null
var _singularity_mat: ShaderMaterial = null

var _active_tweens: Array[Tween] = []
var _anim_time: float = 0.0
var _cloud_time: float = 0.0
var _cloud_active: bool = false
var _speed_scale: float = 1.0
var _light_scale: float = 1.0
var _active_seed: int = 1
var _spin_multiplier: float = 1.0
var _circles_spinning: bool = false
var _ash_emit_timer: float = 0.0
var _ash_emitting_countdown: bool = false
var _smoke_delay_timer: float = 0.0
var _smoke_delay_active: bool = false
var _smoke_emit_timer: float = 0.0
var _smoke_emitting_countdown: bool = false
var _smoke_emit_duration: float = 0.70
var _singularity_jitter: bool = false

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_apply_space_contract()
	_circle_rects = [ground_circle_outer, ground_circle_mid, ground_circle_inner, sky_circle_lower, sky_circle_upper]
	_all_particles = [rising_embers, suction_embers, burst_sparks, burst_sparks_light, falling_ash, aftermath_smoke]
	for rect: ColorRect in _circle_rects:
		rect.pivot_offset = rect.size * 0.5
		_circle_mats.append(_dup_shader_mat(rect))
	for rect: ColorRect in [ground_shockwave, crater_decal, crater_ember_light, singularity_core]:
		rect.pivot_offset = rect.size * 0.5
	_shockwave_mat = _dup_shader_mat(ground_shockwave)
	_cloud_mat = _dup_shader_mat(mushroom_cloud_color)
	_cloud_light_mat = _dup_shader_mat(mushroom_cloud_light)
	_crater_mat = _dup_shader_mat(crater_decal)
	_crater_light_mat = _dup_shader_mat(crater_ember_light)
	_singularity_mat = _dup_shader_mat(singularity_core)
	for p: GPUParticles2D in _all_particles:
		_make_particle_resources_unique(p)
	_apply_seed(_active_seed)
	apply_palette(default_palette)
	_reset_visual_state()

func _exit_tree() -> void:
	_kill_all_tweens()

func _process(delta: float) -> void:
	var dt: float = delta * _speed_scale
	_anim_time += dt
	if _circles_spinning:
		for i: int in range(_circle_rects.size()):
			if _circle_rects[i].visible:
				_circle_rects[i].rotation += _circle_speeds[i] * _spin_multiplier * dt
			_set_mat_float(_anim_time, _circle_mats[i], &"anim_time")
	if singularity_core.visible:
		_set_mat_float(_anim_time, _singularity_mat, &"anim_time")
		if _singularity_jitter:
			var j: float = 0.85 + 0.30 * absf(sin(_anim_time * 42.0))
			singularity_core.scale = Vector2(j, j)
	if ground_shockwave.visible:
		_set_mat_float(_anim_time, _shockwave_mat, &"anim_time")
	if mushroom_cloud_color.visible:
		if _cloud_active:
			_cloud_time += dt
		_set_pair_float(_cloud_time, _cloud_mat, _cloud_light_mat, &"anim_time")
	if _ash_emitting_countdown:
		_ash_emit_timer -= dt
		if _ash_emit_timer <= 0.0:
			_ash_emitting_countdown = false
			falling_ash.emitting = false
	if _smoke_delay_active:
		_smoke_delay_timer -= dt
		if _smoke_delay_timer <= 0.0:
			_smoke_delay_active = false
			aftermath_smoke.visible = true
			aftermath_smoke.restart()
			aftermath_smoke.emitting = true
			_smoke_emit_timer = _smoke_emit_duration
			_smoke_emitting_countdown = true
	if _smoke_emitting_countdown:
		_smoke_emit_timer -= dt
		if _smoke_emit_timer <= 0.0:
			_smoke_emitting_countdown = false
			aftermath_smoke.emitting = false

## 数据驱动换肤接口（传 null 安全回退 default_palette；校准 Light 层防过曝与烟雾柔透色带）
func apply_palette(palette: VfxPalette) -> void:
	var effective: VfxPalette = palette if palette != null else (default_palette if default_palette != null else DEFAULT_PALETTE_RES)
	for m: ShaderMaterial in _circle_mats:
		effective.apply_to_shader(m)
	for m: ShaderMaterial in [_shockwave_mat, _cloud_mat, _cloud_light_mat, _crater_mat, _crater_light_mat, _singularity_mat]:
		effective.apply_to_shader(m)

	var ls: float = _light_scale
	var mc_str: float = clampf(0.28 + effective.light_energy * 0.22, 0.28, 0.78) * ls
	for m: ShaderMaterial in _circle_mats:
		_set_mat_float(mc_str, m, &"light_strength")
	_set_mat_float(mc_str, _shockwave_mat, &"light_strength")
	_set_mat_float(clampf(0.36 + effective.light_energy * 0.24, 0.36, 0.88) * ls, _singularity_mat, &"light_strength")
	_set_mat_float(clampf(0.26 + effective.light_energy * 0.22, 0.26, 0.72) * ls, _crater_light_mat, &"light_strength")
	_set_mat_float(clampf(0.18 + effective.light_energy * 0.16, 0.16, 0.44) * ls, _cloud_light_mat, &"light_strength")

	var p_str: float = clampf(0.28 + effective.light_energy * 0.20, 0.26, 0.72) * ls
	var p_hdr: float = clampf(0.72 + effective.glow_intensity * 0.24, 0.82, 1.30)
	for p: GPUParticles2D in _all_particles:
		effective.apply_to_particles(p)
		_calibrate_particle(p, effective, p_str, p_hdr)
	if is_instance_valid(debris_rocks):
		debris_rocks.apply_palette(effective)

## 严格 4 步防拉丝出池激活协议
func activate_from_pool(data: Dictionary) -> void:
	_kill_all_tweens()
	if data.has("position"):
		global_position = data["position"] as Vector2
	rotation = 0.0
	var flip_x: bool = bool(data["flip"]) if data.has("flip") else false
	scale = Vector2(-1.0 if flip_x else 1.0, 1.0)
	_active_seed = VFXSeed.resolve_seed(data, _active_seed)
	_light_scale = maxf(0.0, float(data["light_scale"])) if data.has("light_scale") else 1.0
	_speed_scale = maxf(0.0, float(data["speed_scale"])) if data.has("speed_scale") else 1.0
	_reset_visual_state()
	_apply_seed(_active_seed)
	apply_palette(data.get("palette", null) as VfxPalette)
	for p: GPUParticles2D in _all_particles:
		p.speed_scale = _speed_scale
	debris_rocks.set_speed_scale(_speed_scale)
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	rising_embers.restart()
	rising_embers.emitting = true

func deactivate_to_pool() -> void:
	_kill_all_tweens()
	_reset_visual_state()
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED

## 阶段 1：地面 3 层 + 高空 2 层魔法阵错峰展开并正反旋转
func begin_chanting(duration: float = 1.8) -> void:
	_circles_spinning = true
	_spin_multiplier = 1.0
	var s: float = maxf(duration, 0.1) / 1.8
	var delays: Array[float] = [0.0, 0.18 * s, 0.36 * s, 0.50 * s, 0.78 * s]
	var durations: Array[float] = [0.55 * s, 0.50 * s, 0.45 * s, 0.48 * s, 0.44 * s]
	for i: int in range(_circle_rects.size()):
		var rect: ColorRect = _circle_rects[i]
		rect.visible = true
		rect.scale = Vector2(0.15, 0.15)
		var tw: Tween = _make_tween()
		tw.tween_interval(delays[i])
		tw.tween_property(rect, "scale", Vector2.ONE, durations[i]).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		if _circle_mats[i] != null:
			var mtw: Tween = _make_tween()
			mtw.tween_interval(delays[i])
			mtw.tween_method(_set_mat_float.bind(_circle_mats[i], &"unfurl_progress"), 0.0, 1.0, durations[i])

## 阶段 2a：加速旋转、向中心坍缩、切换向心抽吸条纹粒子并点亮奇点
func begin_collapse(duration: float) -> void:
	var d: float = maxf(duration, 0.05)
	rising_embers.emitting = false
	suction_embers.visible = true
	suction_embers.restart()
	suction_embers.emitting = true
	_make_tween().tween_property(self, "_spin_multiplier", 4.8, d).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	for i: int in range(_circle_rects.size()):
		_make_tween().tween_property(_circle_rects[i], "scale", Vector2(0.06, 0.06), d).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		if _circle_mats[i] != null:
			_make_tween().tween_method(_set_mat_float.bind(_circle_mats[i], &"collapse_progress"), 0.0, 1.0, d)
	singularity_core.visible = true
	singularity_core.scale = Vector2(0.2, 0.2)
	_singularity_jitter = false
	_make_tween().tween_property(singularity_core, "scale", Vector2.ONE, d).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

## 阶段 2b：死寂停顿，仅余纯白奇点高频微颤
func begin_silence() -> void:
	_circles_spinning = false
	suction_embers.emitting = false
	suction_embers.visible = false
	for rect: ColorRect in _circle_rects:
		rect.visible = false
	singularity_core.visible = true
	singularity_core.scale = Vector2(0.85, 0.85)
	_singularity_jitter = true

## 阶段 2c：黑白冲击帧放大奇点核增强对比
func begin_impact_core() -> void:
	_singularity_jitter = false
	singularity_core.visible = true
	singularity_core.scale = Vector2(1.9, 1.9)

## 阶段 3：一体融合厚重核爆蘑菇云（光柱冲天 -> 云冠自上而下级联展开 -> 基浪翻卷 -> 弹坑渐显）
func begin_detonation(duration: float = 1.4) -> void:
	var det_dur: float = maxf(duration, 0.4)
	singularity_core.visible = false
	_singularity_jitter = false

	ground_shockwave.visible = true
	ground_shockwave.scale = Vector2.ONE
	if _shockwave_mat != null:
		var swm: Tween = _make_tween()
		swm.tween_method(_set_mat_float.bind(_shockwave_mat, &"ring_radius"), 0.06, 0.96, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		swm.parallel().tween_method(_set_mat_float.bind(_shockwave_mat, &"dissolve_progress"), 0.0, 1.0, 0.32).set_delay(0.05)
		swm.tween_callback(ground_shockwave.hide)

	mushroom_cloud_color.visible = true
	mushroom_cloud_light.visible = true
	_cloud_time = 0.0
	_cloud_active = true
	mushroom_cloud_color.scale = Vector2.ONE
	mushroom_cloud_light.scale = Vector2.ONE

	var cmt: Tween = _make_tween()
	cmt.tween_method(_set_pair_float.bind(_cloud_mat, _cloud_light_mat, &"rise_progress"), 0.05, 1.0, 0.24).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	cmt.parallel().tween_method(_set_pair_float.bind(_cloud_mat, _cloud_light_mat, &"beam_collapse"), 0.0, 1.0, 0.36).set_delay(0.10).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	cmt.parallel().tween_method(_set_pair_float.bind(_cloud_mat, _cloud_light_mat, &"cascade_progress"), 0.0, 1.0, det_dur * 0.96).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	cmt.parallel().tween_method(_set_pair_float.bind(_cloud_mat, _cloud_light_mat, &"surge_progress"), 0.0, 1.0, det_dur * 0.90).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	cmt.parallel().tween_method(_set_pair_float.bind(_cloud_mat, _cloud_light_mat, &"heat_shift"), 0.10, 0.00, det_dur * 0.75).set_delay(0.35)

	crater_decal.visible = true
	crater_ember_light.visible = true
	_apply_params(_crater_mat, {"decal_alpha": 0.0})
	_apply_params(_crater_light_mat, {"ember_heat": 1.0, "decal_alpha": 0.0})
	var c_in: Tween = _make_tween()
	c_in.tween_interval(0.26)
	c_in.tween_method(_set_pair_float.bind(_crater_mat, _crater_light_mat, &"decal_alpha"), 0.0, 1.0, 0.24)

	burst_sparks.visible = true
	burst_sparks_light.visible = true
	burst_sparks.restart()
	burst_sparks_light.restart()
	burst_sparks.emitting = true
	burst_sparks_light.emitting = true
	debris_rocks.trigger_burst(_active_seed)

## 阶段 4：一体蘑菇云冷却化烟溶解 + 弹坑由外向内冷却 & 4x4 Bayer 消隐 + 延迟升腾坑底余烟
func begin_dissolve(duration: float) -> void:
	var dt: float = clampf(duration * 0.72, 0.8, 1.35)
	var cm_cloud: Tween = _make_tween()
	cm_cloud.tween_method(_set_pair_float.bind(_cloud_mat, _cloud_light_mat, &"dissolve_progress"), 0.0, 1.0, dt * 1.05)
	cm_cloud.tween_callback(mushroom_cloud_color.hide)
	cm_cloud.tween_callback(mushroom_cloud_light.hide)

	crater_decal.visible = true
	crater_ember_light.visible = true
	var cm: Tween = _make_tween()
	cm.tween_method(_set_mat_float.bind(_crater_light_mat, &"ember_heat"), 1.0, 0.0, dt * 0.90)
	cm.tween_method(_set_pair_float.bind(_crater_mat, _crater_light_mat, &"decal_alpha"), 1.0, 0.0, maxf(duration - dt * 0.90 - 0.12, 0.35))
	cm.tween_callback(crater_decal.hide)
	cm.tween_callback(crater_ember_light.hide)

	falling_ash.visible = true
	falling_ash.restart()
	falling_ash.emitting = true
	_ash_emit_timer = clampf(duration * 0.42, 0.4, 0.85)
	_ash_emitting_countdown = true

	_smoke_delay_timer = 0.45
	_smoke_delay_active = true
	_smoke_emit_duration = clampf(duration * 0.38, 0.38, 0.70)

func get_active_seed() -> int:
	return _active_seed

func _apply_seed(base_seed: int) -> void:
	VFXSeed.apply_particle_seeds(self, base_seed)
	var rng: RandomNumberGenerator = VFXSeed.create_rng(base_seed, &"explosion_shaders")
	for i: int in range(_circle_mats.size()):
		_set_mat_float(rng.randf_range(0.0, 100.0), _circle_mats[i], &"seed_offset")
	_set_mat_float(rng.randf_range(0.0, 100.0), _shockwave_mat, &"seed_offset")
	var crater_seed: float = rng.randf_range(0.0, 100.0)
	_set_mat_float(crater_seed, _crater_mat, &"seed_offset")
	_set_mat_float(crater_seed, _crater_light_mat, &"seed_offset")
	var cloud_off: Vector2 = Vector2(rng.randf_range(-16.0, 16.0), rng.randf_range(-16.0, 16.0))
	_set_mat_vec2(cloud_off, _cloud_mat, &"domain_offset")
	_set_mat_vec2(cloud_off, _cloud_light_mat, &"domain_offset")

func _calibrate_particle(p: GPUParticles2D, effective: VfxPalette, p_str: float, p_hdr: float) -> void:
	var ppm: ParticleProcessMaterial = p.process_material as ParticleProcessMaterial
	if ppm != null:
		if p == suction_embers:
			ppm.gravity = Vector3.ZERO
			if effective.color_ramp != null:
				ppm.color_ramp = effective.color_ramp
		elif p == falling_ash and effective.override_particle_gravity:
			var gy: float = effective.particle_gravity_y
			ppm.gravity = Vector3(ppm.gravity.x, clampf(24.0 + gy * 0.25, 8.0, 26.0) if gy < 0.0 else clampf(24.0 + gy * 0.45, 24.0, 150.0), ppm.gravity.z)
		elif p == aftermath_smoke:
			var gy: float = effective.particle_gravity_y if effective.override_particle_gravity else -22.0
			ppm.gravity = Vector3(ppm.gravity.x, -22.0 if gy < 0.0 else -10.0, ppm.gravity.z)
			ppm.color_ramp = _build_smoke_ramp(effective)
	if p.material is ShaderMaterial:
		var sm: ShaderMaterial = p.material as ShaderMaterial
		if p == burst_sparks or p == falling_ash or p == aftermath_smoke:
			_set_mat_float(1.0, sm, &"hdr_scale")
			if p == aftermath_smoke:
				sm.set_shader_parameter(&"translucent", true)
				sm.set_shader_parameter(&"alpha_scale", 0.55)
		else:
			_set_mat_float(p_str, sm, &"light_strength")
			_set_mat_float(p_hdr, sm, &"hdr_scale")

func _build_smoke_ramp(effective: VfxPalette) -> GradientTexture1D:
	var c_mid: Color = effective.light_color.darkened(0.68)
	var c_dark: Color = effective.light_color.darkened(0.84)
	if effective.color_ramp != null and effective.color_ramp.gradient != null:
		c_mid = effective.color_ramp.gradient.sample(0.22).darkened(0.24)
		c_dark = effective.color_ramp.gradient.sample(0.0).darkened(0.20)
	var g: Gradient = Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	g.offsets = PackedFloat32Array([0.0, 0.42, 0.75])
	g.colors = PackedColorArray([Color(c_mid.r, c_mid.g, c_mid.b, 0.80), Color(c_dark.r, c_dark.g, c_dark.b, 0.52), Color(c_dark.r, c_dark.g, c_dark.b, 0.0)])
	var tex: GradientTexture1D = GradientTexture1D.new()
	tex.width = 64
	tex.gradient = g
	return tex

func _reset_visual_state() -> void:
	_anim_time = 0.0
	_cloud_time = 0.0
	_cloud_active = false
	_spin_multiplier = 1.0
	_circles_spinning = false
	_ash_emitting_countdown = false
	_ash_emit_timer = 0.0
	_smoke_delay_active = false
	_smoke_delay_timer = 0.0
	_smoke_emitting_countdown = false
	_smoke_emit_timer = 0.0
	_singularity_jitter = false
	for i: int in range(_circle_rects.size()):
		_circle_rects[i].visible = false
		_circle_rects[i].rotation = 0.0
		_circle_rects[i].scale = Vector2.ONE
		_apply_params(_circle_mats[i], {"anim_time": 0.0, "unfurl_progress": 0.0, "collapse_progress": 0.0, "dissolve_progress": 0.0})
	for rect: ColorRect in [ground_shockwave, mushroom_cloud_color, mushroom_cloud_light, crater_decal, crater_ember_light, singularity_core]:
		rect.visible = false
		rect.scale = Vector2.ONE
	_apply_params(_shockwave_mat, {"anim_time": 0.0, "ring_radius": 0.08, "dissolve_progress": 0.0})
	var cloud_reset: Dictionary = {
		"anim_time": 0.0, "rise_progress": 0.0, "cascade_progress": 0.0,
		"surge_progress": 0.0, "dissolve_progress": 0.0, "beam_collapse": 0.0, "heat_shift": 0.0,
	}
	_apply_params(_cloud_mat, cloud_reset)
	_apply_params(_cloud_light_mat, cloud_reset)
	_apply_params(_crater_mat, {"decal_alpha": 0.0})
	_apply_params(_crater_light_mat, {"ember_heat": 1.0, "decal_alpha": 0.0})
	for p: GPUParticles2D in _all_particles:
		p.emitting = false
	debris_rocks.reset()
	suction_embers.visible = true

func _make_particle_resources_unique(p: GPUParticles2D) -> void:
	if p.process_material is ParticleProcessMaterial:
		var ppm: ParticleProcessMaterial = p.process_material.duplicate() as ParticleProcessMaterial
		ppm.set_meta(VfxPalette.META_PPM_UNIQUE, true)
		p.process_material = ppm
	if p.material is ShaderMaterial:
		var sm: ShaderMaterial = p.material.duplicate() as ShaderMaterial
		sm.set_meta(VfxPalette.META_MAT_UNIQUE, true)
		p.material = sm

func _dup_shader_mat(rect: ColorRect) -> ShaderMaterial:
	if rect.material is ShaderMaterial:
		var m: ShaderMaterial = rect.material.duplicate() as ShaderMaterial
		rect.material = m
		return m
	return null

func _make_tween() -> Tween:
	var tw: Tween = create_tween()
	tw.set_speed_scale(_speed_scale)
	_active_tweens.append(tw)
	return tw

func _kill_all_tweens() -> void:
	for tw: Tween in _active_tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_active_tweens.clear()

func _set_mat_float(value: float, mat: ShaderMaterial, param_name: StringName) -> void:
	if mat != null:
		mat.set_shader_parameter(param_name, value)

func _set_mat_vec2(value: Vector2, mat: ShaderMaterial, param_name: StringName) -> void:
	if mat != null:
		mat.set_shader_parameter(param_name, value)

func _set_pair_float(value: float, mat_a: ShaderMaterial, mat_b: ShaderMaterial, param_name: StringName) -> void:
	if mat_a != null:
		mat_a.set_shader_parameter(param_name, value)
	if mat_b != null:
		mat_b.set_shader_parameter(param_name, value)

func _apply_space_contract() -> void:
	for p: String in ["ColorLayer/CraterPivot", "LightLayer/CraterLightPivot", "LightLayer/GroundMagicPivot", "LightLayer/GroundWavePivot", "LightLayer/SkyMagicLowerPivot", "LightLayer/SkyMagicUpperPivot", "LightLayer/Particles/SuctionEmbers"]:
		(get_node(p) as Node2D).scale = VfxSpace.GROUND_SCALE
	var z_map: Dictionary = {
		"ColorLayer/CraterPivot": VfxSpace.Z_GROUND_DECAL,
		"LightLayer/CraterLightPivot": VfxSpace.Z_GROUND_DECAL + 1,
		"ColorLayer/AftermathSmoke": VfxSpace.Z_GROUND_DECAL + 2,
		"LightLayer/GroundMagicPivot": VfxSpace.Z_GROUND_DECAL + 3,
		"LightLayer/GroundWavePivot": VfxSpace.Z_GROUND_DECAL + 4,
		"LightLayer/SkyMagicLowerPivot": VfxSpace.Z_AIRBORNE,
		"LightLayer/SkyMagicUpperPivot": VfxSpace.Z_AIRBORNE + 1,
		"ColorLayer/BlastBody": VfxSpace.Z_AIRBORNE + 2,
		"LightLayer/BlastLightBody": VfxSpace.Z_AIRBORNE + 3,
		"ColorLayer/Particles": VfxSpace.Z_AIRBORNE + 4,
		"LightLayer/Particles": VfxSpace.Z_AIRBORNE + 5,
		"LightLayer/SingularityCore": VfxSpace.Z_AIRBORNE + 6,
	}
	for p: String in z_map.keys():
		(get_node(p) as CanvasItem).z_index = int(z_map[p])

func _apply_params(mat: ShaderMaterial, params: Dictionary) -> void:
	if mat == null:
		return
	for key: String in params.keys():
		mat.set_shader_parameter(StringName(key), params[key])
