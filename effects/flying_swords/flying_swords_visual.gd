class_name FlyingSwordsVisual
extends Node2D

## 6 把御剑齐飞的纯视觉宿主（运行于 PixelVFXLayer 离屏 SubViewport）。
## 统一管理 6 个 FlyingSwordUnit、地面/空中光环、交叉斩击、双层孪生粒子与调色板。

signal pool_finished(node: Node)

const DEFAULT_PALETTE: VfxPalette = preload("./flying_swords_palette.tres")
const SLOT_ANGLES_DEG: Array[float] = [-65.0, -39.0, -13.0, 13.0, 39.0, 65.0]
const CROSS_SLASH_DUR: float = 0.22
const FINISHER_SLASH_DUR: float = 0.30
const RING_DUR: float = 0.36

@onready var _ground_ring_root: Node2D = $GroundRingRoot
@onready var _ground_ring_light: ColorRect = $GroundRingRoot/GroundRingLight
@onready var _swords_root: Node2D = $SwordsRoot
@onready var _cross_slash_0: ColorRect = $ImpactFXRoot/CrossSlash0
@onready var _cross_slash_1: ColorRect = $ImpactFXRoot/CrossSlash1
@onready var _air_ring_light: ColorRect = $ImpactFXRoot/AirRingLight
@onready var _hit_burst_0_c: GPUParticles2D = $ImpactFXRoot/HitBurst0Color
@onready var _hit_burst_1_c: GPUParticles2D = $ImpactFXRoot/HitBurst1Color
@onready var _hit_burst_2_c: GPUParticles2D = $ImpactFXRoot/HitBurst2Color
@onready var _hit_burst_0_l: GPUParticles2D = $ImpactFXRoot/HitBurst0Light
@onready var _hit_burst_1_l: GPUParticles2D = $ImpactFXRoot/HitBurst1Light
@onready var _hit_burst_2_l: GPUParticles2D = $ImpactFXRoot/HitBurst2Light
@onready var _finisher_sparks_c: GPUParticles2D = $ImpactFXRoot/FinisherSparksColor
@onready var _finisher_sparks_l: GPUParticles2D = $ImpactFXRoot/FinisherSparksLight

var _units: Array[FlyingSwordUnit] = []
var _burst_colors: Array[GPUParticles2D] = []
var _burst_lights: Array[GPUParticles2D] = []
var _all_particles: Array[GPUParticles2D] = []
var _cross_slashes: Array[ColorRect] = []
var _cross_mats: Array[ShaderMaterial] = []
var _cross_ages: Array[float] = [-1.0, -1.0]
var _cross_durs: Array[float] = [CROSS_SLASH_DUR, CROSS_SLASH_DUR]
var _ground_ring_mat: ShaderMaterial = null
var _air_ring_mat: ShaderMaterial = null
var _ground_ring_age: float = -1.0
var _air_ring_age: float = -1.0
var _seed: int = 1
var _light_scale: float = 1.0
var _speed_scale: float = 1.0
var _anim_time: float = 0.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ground_ring_root.scale = VfxSpace.GROUND_SCALE
	for i in range(6):
		var u: FlyingSwordUnit = _swords_root.get_child(i) as FlyingSwordUnit
		if u != null:
			_units.append(u)
	_burst_colors = [_hit_burst_0_c, _hit_burst_1_c, _hit_burst_2_c]
	_burst_lights = [_hit_burst_0_l, _hit_burst_1_l, _hit_burst_2_l]
	_all_particles = [_hit_burst_0_c, _hit_burst_1_c, _hit_burst_2_c, _hit_burst_0_l, _hit_burst_1_l, _hit_burst_2_l, _finisher_sparks_c, _finisher_sparks_l]
	_cross_slashes = [_cross_slash_0, _cross_slash_1]
	_cross_mats = [_dup_mat(_cross_slash_0), _dup_mat(_cross_slash_1)]
	_ground_ring_mat = _dup_mat(_ground_ring_light)
	_air_ring_mat = _dup_mat(_air_ring_light)
	apply_palette(DEFAULT_PALETTE)
	_reset_all_visuals()


func activate_from_pool(data: Dictionary) -> void:
	# 4 步出池防拉丝：1) 清空隐藏 2) 重置参数 3) 恢复可见 4) 配置种子与状态
	_reset_all_visuals()
	_anim_time = 0.0
	_light_scale = maxf(0.0, float(data.get("light_scale", 1.0)))
	_speed_scale = maxf(0.0, float(data.get("speed_scale", 1.0)))
	_seed = VFXSeed.resolve_seed(data, 1)
	var pal: VfxPalette = data.get("palette", null) as VfxPalette
	var caster_world: Vector2 = data.get("caster_pos", data.get("position", global_position)) as Vector2
	var has_flip: bool = data.has("flip") and bool(data["flip"])
	var default_dir: float = -1.0 if has_flip else 1.0
	var target_world: Vector2 = data.get("target_pos", VfxSpace.clamp_to_arena(caster_world + Vector2(180.0 * default_dir, 0.0))) as Vector2
	var caster_local: Vector2 = to_local(caster_world)
	var target_local: Vector2 = to_local(target_world)
	var facing: float = 1.0 if target_local.x >= caster_local.x else -1.0
	if data.has("flip") and absf(target_local.x - caster_local.x) < 0.001:
		facing = default_dir
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	apply_palette(pal)
	VFXSeed.apply_particle_seeds(self, _seed)
	set_vfx_speed(_speed_scale)
	var rng: RandomNumberGenerator = VFXSeed.create_rng(_seed, &"cast_routes")
	var order: Array[int] = [0, 1, 2, 3, 4, 5]
	var atk_bands: Array[float] = [-84.0, -56.0, -28.0, 18.0, 34.0, -10.0]
	var ret_bands: Array[float] = [-86.0, -58.0, -30.0, 20.0, 36.0, -12.0]
	var hov_bands: Array[float] = [-46.0, -30.0, -14.0, 0.0, 12.0, 22.0]
	_shuffle_ints(order, rng); _shuffle_floats(atk_bands, rng)
	_shuffle_floats(ret_bands, rng); _shuffle_floats(hov_bands, rng)
	for k in range(order.size()):
		var slot_idx: int = order[k]
		if slot_idx < _units.size():
			_units[slot_idx].configure(slot_idx, k, deg_to_rad(SLOT_ANGLES_DEG[slot_idx]), caster_local, target_local, facing, _seed, Vector3(atk_bands[k], ret_bands[k], hov_bands[k]))
	sync_timeline(0.0, 0.0)


func deactivate_to_pool() -> void:
	_reset_all_visuals()


func apply_palette(palette: VfxPalette) -> void:
	var pal: VfxPalette = palette if palette != null else DEFAULT_PALETTE
	var steps: int = maxi(1, pal.get_color_count())
	for mat in [_ground_ring_mat, _air_ring_mat, _cross_mats[0], _cross_mats[1]]:
		if mat != null:
			pal.apply_to_shader(mat)
			mat.set_shader_parameter(&"ramp_steps", steps)
	_set_mat(_ground_ring_mat, &"light_strength", 0.78 * _light_scale)
	_set_mat(_air_ring_mat, &"light_strength", 0.85 * _light_scale)
	for mat in _cross_mats:
		_set_mat(mat, &"light_strength", 0.95 * _light_scale)
	for gp in _all_particles:
		pal.apply_to_particles(gp)
	# 锁定所有 Mix 粒子 hdr_scale = 1.0，防止 Bloom 冲白核心像素
	for gp in [_hit_burst_0_c, _hit_burst_1_c, _hit_burst_2_c, _finisher_sparks_c]:
		_tune_particle(gp, -1.0)
	for gp in _burst_lights:
		_tune_particle(gp, 0.65 * _light_scale)
	_tune_particle(_finisher_sparks_l, 0.80 * _light_scale)
	for u in _units:
		u.apply_palette(pal, _light_scale)


func sync_timeline(elapsed: float, dt: float) -> void:
	_anim_time = elapsed
	for u in _units:
		u.sync_timeline(elapsed, dt)
	for i in range(2):
		if _cross_ages[i] >= 0.0:
			_cross_ages[i] += maxf(0.0, dt)
			var p: float = _cross_ages[i] / _cross_durs[i]
			_cross_slashes[i].visible = p < 1.0
			if p >= 1.0:
				_cross_ages[i] = -1.0
			else:
				_set_mat(_cross_mats[i], &"anim_time", elapsed)
				_set_mat(_cross_mats[i], &"progress", p)
	_ground_ring_age = _step_ring(_ground_ring_light, _ground_ring_mat, _ground_ring_age, dt, elapsed)
	_air_ring_age = _step_ring(_air_ring_light, _air_ring_mat, _air_ring_age, dt, elapsed)


func trigger_hit_impact(hit_index: int, hit_air_pos: Vector2, hit_ground_pos: Vector2, is_finisher: bool) -> void:
	var air_local: Vector2 = to_local(hit_air_pos).round()
	var ground_local: Vector2 = to_local(hit_ground_pos).round()
	var burst_idx: int = posmod(hit_index, _burst_colors.size())
	_fire_particle(_burst_colors[burst_idx], air_local)
	_fire_particle(_burst_lights[burst_idx], air_local)
	var slash_idx: int = posmod(hit_index, 2)
	var slash_node: ColorRect = _cross_slashes[slash_idx]
	var rng: RandomNumberGenerator = VFXSeed.create_rng(_seed, StringName("slash_%d" % hit_index))
	slash_node.pivot_offset = Vector2(24.0, 24.0)
	slash_node.position = air_local - Vector2(24.0, 24.0)
	slash_node.rotation = rng.randf_range(-0.45, 0.45) + (0.0 if slash_idx == 0 else PI * 0.25)
	slash_node.scale = Vector2.ONE * (1.35 if is_finisher else 0.95)
	slash_node.visible = true
	_cross_ages[slash_idx] = 0.0
	_cross_durs[slash_idx] = FINISHER_SLASH_DUR if is_finisher else CROSS_SLASH_DUR
	_set_mat(_cross_mats[slash_idx], &"seed_offset", float(hit_index) * 7.3)
	_set_mat(_cross_mats[slash_idx], &"anim_time", _anim_time)
	_set_mat(_cross_mats[slash_idx], &"progress", 0.02)
	if is_finisher:
		_fire_particle(_finisher_sparks_c, air_local)
		_fire_particle(_finisher_sparks_l, air_local)
		_ground_ring_root.position = ground_local
		_air_ring_light.position = air_local - Vector2(40.0, 40.0)
		_ground_ring_light.visible = true
		_air_ring_light.visible = true
		_ground_ring_age = 0.0
		_air_ring_age = 0.0
		for mat in [_ground_ring_mat, _air_ring_mat]:
			_set_mat(mat, &"progress", 0.02)
			_set_mat(mat, &"anim_time", _anim_time)


func set_vfx_speed(new_speed: float) -> void:
	_speed_scale = maxf(0.0, new_speed)
	for gp in _all_particles:
		gp.speed_scale = _speed_scale


func _reset_all_visuals() -> void:
	for u in _units:
		u.clear_unit()
	for gp in _all_particles:
		gp.restart(); gp.emitting = false; gp.visible = false
	for i in range(2):
		_cross_ages[i] = -1.0; _cross_slashes[i].visible = false; _set_mat(_cross_mats[i], &"progress", 0.0)
	_ground_ring_age = -1.0; _air_ring_age = -1.0
	_ground_ring_light.visible = false; _air_ring_light.visible = false
	_set_mat(_ground_ring_mat, &"progress", 0.0); _set_mat(_air_ring_mat, &"progress", 0.0)


func _step_ring(rect: ColorRect, mat: ShaderMaterial, age: float, dt: float, elapsed: float) -> float:
	if age < 0.0:
		return -1.0
	var next_age: float = age + maxf(0.0, dt)
	var p: float = next_age / RING_DUR
	rect.visible = p < 1.0
	if p >= 1.0:
		return -1.0
	_set_mat(mat, &"anim_time", elapsed)
	_set_mat(mat, &"progress", p)
	return next_age


func _fire_particle(gp: GPUParticles2D, local_pos: Vector2) -> void:
	gp.position = local_pos; gp.visible = true; gp.restart(); gp.emitting = true


func _tune_particle(gp: GPUParticles2D, light_strength: float) -> void:
	if gp.material is ShaderMaterial:
		var sm: ShaderMaterial = gp.material as ShaderMaterial
		if light_strength < 0.0:
			sm.set_shader_parameter(&"hdr_scale", 1.0)
		else:
			sm.set_shader_parameter(&"light_strength", light_strength)


func _set_mat(mat: ShaderMaterial, key: StringName, val: float) -> void:
	if mat != null:
		mat.set_shader_parameter(key, val)


func _dup_mat(item: CanvasItem) -> ShaderMaterial:
	if item.material is ShaderMaterial:
		var m: ShaderMaterial = (item.material as ShaderMaterial).duplicate() as ShaderMaterial
		item.material = m
		return m
	return null


static func _shuffle_ints(arr: Array[int], rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = arr[i]; arr[i] = arr[j]; arr[j] = tmp


static func _shuffle_floats(arr: Array[float], rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: float = arr[i]; arr[i] = arr[j]; arr[j] = tmp
