class_name GreatFireballVisual
extends Node2D

## 供 VFXPool 对象池自动监听回收（若由 GreatFireball 托管回收则由逻辑侧统一调用 recycle）
signal pool_finished(node: Node)

const DEFAULT_TURBULENCE := 0.55
const DEFAULT_PALETTE_RES := preload("res://common/palettes/palette_fire.tres")
const IMPACT_HELPER := preload("./great_fireball_impact.gd")

@export var default_palette: VfxPalette = DEFAULT_PALETTE_RES
@export var default_seed: int = 1

@onready var smoke_particles: GPUParticles2D = $ColorLayer/SmokeParticles
@onready var explosion_smoke: GPUParticles2D = $ColorLayer/ExplosionSmoke
@onready var body_color: ColorRect = $ColorLayer/BodyColor
@onready var spark_particles: GPUParticles2D = $ColorLayer/SparkParticles
@onready var explosion_sparks: GPUParticles2D = $ColorLayer/ExplosionSparks
@onready var explosion_streaks: GPUParticles2D = $ColorLayer/ExplosionStreaks

@onready var body_light: ColorRect = $LightLayer/BodyLight
@onready var spark_light_twin: GPUParticles2D = $LightLayer/SparkLightTwin
@onready var explosion_sparks_light_twin: GPUParticles2D = $LightLayer/ExplosionSparksLightTwin
@onready var explosion_streaks_light_twin: GPUParticles2D = $LightLayer/ExplosionStreaksLightTwin

var _body_color_mat: ShaderMaterial = null
var _body_light_mat: ShaderMaterial = null
var _all_particles: Array[GPUParticles2D] = []
var _color_particles: Array[GPUParticles2D] = []
var _light_twins: Array[GPUParticles2D] = []
var _default_gravities: Dictionary = {}
var _default_ramps: Dictionary = {}
var _base_speed_scales: Dictionary = {}

var _active_palette: VfxPalette = null
var _smoke_ramp_tex: GradientTexture1D = null
var _anim_time: float = 0.0
var _speed_scale: float = 1.0
var _light_scale: float = 1.0
var _active_seed: int = 1


func _ready() -> void:
	z_index = VfxSpace.Z_AIRBORNE
	($ColorLayer as Node2D).z_index = 0
	($LightLayer as Node2D).z_index = 1
	_body_color_mat = _duplicate_rect_material(body_color, "BodyColor")
	_body_light_mat = _duplicate_rect_material(body_light, "BodyLight")

	_color_particles = [
		smoke_particles,
		explosion_smoke,
		spark_particles,
		explosion_sparks,
		explosion_streaks,
	]
	_light_twins = [
		spark_light_twin,
		explosion_sparks_light_twin,
		explosion_streaks_light_twin,
	]
	_all_particles = []
	_all_particles.append_array(_color_particles)
	_all_particles.append_array(_light_twins)

	for gp in _all_particles:
		_isolate_particle_resources(gp)

	apply_palette(null)


func _process(delta: float) -> void:
	if not visible:
		return
	_anim_time += delta * _speed_scale
	_set_body_param(&"anim_time", _anim_time)


## 数据驱动换肤入口（null 安全：未传入时回退 default_palette 防止对象池复用串色）
func apply_palette(palette: VfxPalette) -> void:
	var eff: VfxPalette = palette if palette != null else default_palette
	_active_palette = eff
	if eff == null:
		return

	var steps: int = clampi(eff.get_color_count(), 2, 16)
	_apply_body_palette(eff, steps)
	_smoke_ramp_tex = _build_smoke_ramp_texture(eff)

	_apply_color_particle_palette(smoke_particles, eff, 0.75 if eff.particle_gravity_y <= 0.0 else 0.35, true)
	_apply_color_particle_palette(explosion_smoke, eff, 0.90 if eff.particle_gravity_y <= 0.0 else 0.22, true)
	_apply_color_particle_palette(spark_particles, eff, 1.0, false)
	_apply_color_particle_palette(explosion_sparks, eff, 1.0, false)
	_apply_color_particle_palette(explosion_streaks, eff, 0.55, false)

	_apply_light_twin_palette(spark_light_twin, spark_particles, eff, 0.22)
	_apply_light_twin_palette(explosion_sparks_light_twin, explosion_sparks, eff, 0.34)
	_apply_light_twin_palette(explosion_streaks_light_twin, explosion_streaks, eff, 0.34)


## 对象池出池激活：严格按“1.归位缩放 -> 2.换肤/种子/重置 Shader -> 3.恢复显示 -> 4.restart() 粒子”顺序执行
func activate_from_pool(data: Dictionary) -> void:
	# 1. 先归位与重置旋转/缩放/倍速，防止 local_coords = false 粒子从上次位置拉丝
	if data.has("position"):
		global_position = data["position"] as Vector2
	if data.has("rotation"):
		rotation = float(data["rotation"])
	var flip_x: bool = bool(data["flip"]) if data.has("flip") else false
	scale = Vector2(-1.0 if flip_x else 1.0, 1.0)
	_speed_scale = maxf(float(data["speed_scale"]), 0.0) if data.has("speed_scale") else 1.0
	_light_scale = maxf(float(data["light_scale"]), 0.0) if data.has("light_scale") else 1.0
	_apply_particle_speed_scales(_speed_scale)

	_set_explosion_rotation(0.0)

	# 2. 注入调色板、确定性种子并重置全部动态 Shader uniform（含显式 anim_time）
	var pal: VfxPalette = IMPACT_HELPER.resolve_palette_from_params(data, default_palette)
	apply_palette(pal)

	_active_seed = VFXSeed.resolve_seed(data, default_seed)
	VFXSeed.apply_particle_seeds(self, _active_seed)
	var shader_seed_offset: float = float(VFXSeed.derive(_active_seed, &"shader") % 1024) * 0.03125

	var init_nozzle_x: float = float(data.get("nozzle_x", -10.0))
	var anim_fps_val: float = float(data["anim_fps"]) if data.has("anim_fps") else 16.0
	_anim_time = 0.0
	_set_body_param(&"anim_time", 0.0)
	_set_body_param(&"anim_fps", anim_fps_val)
	_set_body_param(&"seed_offset", shader_seed_offset)
	_set_body_param(&"launch_progress", 0.0)
	_set_body_param(&"nozzle_x", init_nozzle_x)
	_set_body_param(&"jet_presence", 1.0)
	_set_body_param(&"explode_progress", 0.0)
	_set_body_param(&"flash_amount", 0.0)
	_set_body_param(&"use_occlusion", 0.0)
	if _body_light_mat != null:
		_body_light_mat.set_shader_parameter(&"light_scale", _light_scale)
	body_color.visible = true
	body_light.visible = true

	# 3. 恢复可见性与处理模式
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT

	# 4. 清空旧爆炸粒子缓冲，并在新发射点同步 restart() 尾迹与 Light Twin 粒子
	_restart_and_stop(explosion_sparks)
	_restart_and_stop(explosion_sparks_light_twin)
	_restart_and_stop(explosion_streaks)
	_restart_and_stop(explosion_streaks_light_twin)
	_restart_and_stop(explosion_smoke)

	_set_trail_ratio(0.35)
	_restart_and_emit(spark_particles)
	_restart_and_emit(spark_light_twin)
	_restart_and_emit(smoke_particles)


## 对象池入池休眠
func deactivate_to_pool() -> void:
	for gp in _all_particles:
		gp.emitting = false
	_apply_particle_speed_scales(1.0)

	_anim_time = 0.0
	_speed_scale = 1.0
	_light_scale = 1.0

	body_color.visible = false
	body_light.visible = false
	_set_body_param(&"anim_time", 0.0)
	_set_body_param(&"flash_amount", 0.0)
	_set_body_param(&"explode_progress", 0.0)
	_set_body_param(&"use_occlusion", 0.0)

	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED


func reset_for_launch(initial_nozzle_x: float = -10.0) -> void:
	activate_from_pool({
		"position": global_position,
		"rotation": rotation,
		"nozzle_x": initial_nozzle_x,
	})


func update_launch(ease_t: float, local_nozzle_x: float, jet_pres: float = 1.0) -> void:
	_set_body_param(&"launch_progress", ease_t)
	_set_body_param(&"nozzle_x", local_nozzle_x)
	_set_body_param(&"jet_presence", jet_pres)
	_set_trail_ratio(lerpf(0.35, 1.0, ease_t))


func enter_flight(local_nozzle_x: float, jet_pres: float = 1.0) -> void:
	_set_body_param(&"launch_progress", 1.0)
	_set_body_param(&"nozzle_x", local_nozzle_x)
	_set_body_param(&"jet_presence", jet_pres)
	_set_trail_ratio(1.0)


func update_flight_tail(jet_pres: float, local_nozzle_x: float) -> void:
	_set_body_param(&"jet_presence", jet_pres)
	_set_body_param(&"nozzle_x", local_nozzle_x)


func trigger_explosion(
	impact_normal: Vector2 = Vector2.ZERO,
	occlusion_dists: PackedFloat32Array = PackedFloat32Array()
) -> void:
	spark_particles.emitting = false
	spark_light_twin.emitting = false
	smoke_particles.emitting = false

	if occlusion_dists.size() == 64:
		_set_body_param(&"use_occlusion", 1.0)
		_set_body_param(&"occlusion_dists", occlusion_dists)
	else:
		_set_body_param(&"use_occlusion", 0.0)

	if impact_normal.length_squared() > 0.01:
		_set_explosion_rotation(impact_normal.angle())

	_restart_and_emit(explosion_sparks)
	_restart_and_emit(explosion_sparks_light_twin)
	_restart_and_emit(explosion_streaks)
	_restart_and_emit(explosion_streaks_light_twin)
	_restart_and_emit(explosion_smoke)

	_set_body_param(&"flash_amount", 1.0)
	_set_body_param(&"explode_progress", 0.01)


func update_explosion(exp_t: float, is_flashing: bool) -> void:
	_set_body_param(&"flash_amount", 1.0 if is_flashing else 0.0)
	_set_body_param(&"explode_progress", exp_t)
	if exp_t >= 1.0:
		body_color.visible = false
		body_light.visible = false


## 未发生碰撞、飞出远端后的静默收尾（不触发任何爆炸效果）
func stop_silently() -> float:
	body_color.visible = false
	body_light.visible = false
	spark_particles.emitting = false
	spark_light_twin.emitting = false
	smoke_particles.emitting = false
	return maxf(spark_particles.lifetime, smoke_particles.lifetime)


func get_max_explosion_particle_lifetime() -> float:
	var max_life: float = maxf(
		explosion_sparks.lifetime,
		maxf(explosion_smoke.lifetime, explosion_streaks.lifetime)
	)
	return max_life / maxf(_speed_scale, 0.001)


func _duplicate_rect_material(rect: ColorRect, label: String) -> ShaderMaterial:
	if rect.material is ShaderMaterial:
		var mat: ShaderMaterial = rect.material.duplicate() as ShaderMaterial
		mat.set_meta(VfxPalette.META_MAT_UNIQUE, true)
		rect.material = mat
		return mat
	push_warning("GreatFireballVisual: %s 未挂载 ShaderMaterial。" % label)
	return null


func _isolate_particle_resources(gp: GPUParticles2D) -> void:
	gp.use_fixed_seed = true
	_base_speed_scales[gp] = gp.speed_scale
	if gp.process_material is ParticleProcessMaterial:
		var ppm: ParticleProcessMaterial = gp.process_material.duplicate() as ParticleProcessMaterial
		ppm.set_meta(VfxPalette.META_PPM_UNIQUE, true)
		gp.process_material = ppm
		_default_gravities[gp] = ppm.gravity
		_default_ramps[gp] = ppm.color_ramp
	if gp.material is ShaderMaterial:
		var sm: ShaderMaterial = gp.material.duplicate() as ShaderMaterial
		sm.set_meta(VfxPalette.META_MAT_UNIQUE, true)
		gp.material = sm


func _apply_body_palette(eff: VfxPalette, steps: int) -> void:
	if _body_color_mat != null:
		eff.apply_to_shader(_body_color_mat)
		_body_color_mat.set_shader_parameter(&"ramp_steps", steps)
		if not eff.override_noise_turbulence:
			_body_color_mat.set_shader_parameter(&"noise_turbulence", DEFAULT_TURBULENCE)
	if _body_light_mat != null:
		eff.apply_to_shader(_body_light_mat)
		_body_light_mat.set_shader_parameter(&"ramp_steps", steps)
		_body_light_mat.set_shader_parameter(&"light_scale", _light_scale)
		if not eff.override_noise_turbulence:
			_body_light_mat.set_shader_parameter(&"noise_turbulence", DEFAULT_TURBULENCE)


func _apply_color_particle_palette(
	gp: GPUParticles2D,
	eff: VfxPalette,
	gravity_scale: float,
	is_smoke: bool
) -> void:
	eff.apply_to_particles(gp)
	if gp.process_material is ParticleProcessMaterial:
		var ppm: ParticleProcessMaterial = gp.process_material as ParticleProcessMaterial
		if is_smoke and _smoke_ramp_tex != null:
			ppm.color_ramp = _smoke_ramp_tex
		if eff.override_particle_gravity:
			ppm.gravity = Vector3(ppm.gravity.x, eff.particle_gravity_y * gravity_scale, ppm.gravity.z)
		elif _default_gravities.has(gp):
			ppm.gravity = _default_gravities[gp] as Vector3
	if gp.material is ShaderMaterial:
		var sm: ShaderMaterial = gp.material as ShaderMaterial
		# Color/Soft 层强制锁定 LDR Mix，杜绝 glow_intensity 透传导致实体层过曝发糊
		sm.set_shader_parameter(&"hdr_scale", 1.0)
		sm.set_shader_parameter(&"translucent", is_smoke)
		sm.set_shader_parameter(&"alpha_scale", 0.85 if is_smoke else 1.0)


func _apply_light_twin_palette(
	twin: GPUParticles2D,
	partner: GPUParticles2D,
	eff: VfxPalette,
	strength_mult: float
) -> void:
	eff.apply_to_particles(twin)
	if twin.process_material is ParticleProcessMaterial and partner.process_material is ParticleProcessMaterial:
		var twin_ppm: ParticleProcessMaterial = twin.process_material as ParticleProcessMaterial
		var partner_ppm: ParticleProcessMaterial = partner.process_material as ParticleProcessMaterial
		# 强制与 Color 搭档使用完全一致的重力，确保 Light Twin 永不错位
		twin_ppm.gravity = partner_ppm.gravity
	if twin.material is ShaderMaterial:
		var sm: ShaderMaterial = twin.material as ShaderMaterial
		sm.set_shader_parameter(&"light_strength", eff.light_energy * strength_mult * _light_scale)
		sm.set_shader_parameter(&"hdr_scale", clampf(eff.glow_intensity * 0.65, 0.35, 1.75))
		sm.set_shader_parameter(&"quantize_steps", 4.0)


func _build_smoke_ramp_texture(eff: VfxPalette) -> GradientTexture1D:
	var bands: PackedColorArray = IMPACT_HELPER.sample_palette_bands(eff, 5)
	var cool_a: Color = bands[2]
	var cool_b: Color = bands[1]
	var cool_c: Color = bands[0]
	var g: Gradient = Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	g.offsets = PackedFloat32Array([0.0, 0.22, 0.58, 0.82])
	g.colors = PackedColorArray([
		Color(cool_a.r, cool_a.g, cool_a.b, 1.0),
		Color(cool_b.r, cool_b.g, cool_b.b, 0.85),
		Color(cool_c.r, cool_c.g, cool_c.b, 0.48),
		Color(cool_c.r, cool_c.g, cool_c.b, 0.0),
	])
	var tex: GradientTexture1D = GradientTexture1D.new()
	tex.width = 64
	tex.gradient = g
	return tex


func _set_body_param(param: StringName, value: Variant) -> void:
	if _body_color_mat != null:
		_body_color_mat.set_shader_parameter(param, value)
	if _body_light_mat != null:
		_body_light_mat.set_shader_parameter(param, value)


func _set_explosion_rotation(angle: float) -> void:
	explosion_smoke.rotation = angle
	explosion_sparks.rotation = angle
	explosion_sparks_light_twin.rotation = angle
	explosion_streaks.rotation = angle
	explosion_streaks_light_twin.rotation = angle


func _set_trail_ratio(ratio: float) -> void:
	spark_particles.amount_ratio = ratio
	spark_light_twin.amount_ratio = ratio
	smoke_particles.amount_ratio = ratio


func _apply_particle_speed_scales(mult: float) -> void:
	var safe_mult: float = maxf(mult, 0.0)
	for gp in _all_particles:
		var base_s: float = float(_base_speed_scales.get(gp, 1.0))
		gp.speed_scale = base_s * safe_mult


func _restart_and_stop(gp: GPUParticles2D) -> void:
	gp.restart()
	gp.emitting = false


func _restart_and_emit(gp: GPUParticles2D) -> void:
	gp.restart()
	gp.emitting = true
