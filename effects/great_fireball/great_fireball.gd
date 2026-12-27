class_name GreatFireball
extends Area2D

## 仅在碰撞命中物体时发出，外部战斗系统可连接此信号处理范围伤害或受击反馈
signal exploded(hit_position: Vector2, hit_target: Node)
## 按 VFXStageDirector 鸭子类型契约发射打击感锚点（顿帧/整数震屏/音效相位）
signal hit_cue_requested(cue: VFXHitCue)
## 生命周期结束后发出，通知 VFXPool 自动回收
signal pool_finished(node: Node)

enum State { LAUNCHING, FLYING, EXPLODING, DESPAWNING }

const VISUAL_SCENE := preload("./great_fireball_visual.tscn")
const FORGING_SPARK_SCENE := preload("./forging_spark.tscn")
const FORGING_SPARK_VISUAL_SCENE := preload("./forging_spark_visual.tscn")
const IMPACT_HELPER := preload("./great_fireball_impact.gd")
const DEFAULT_TIMING_RES := preload("./great_fireball_timing.tres")
const DEFAULT_PALETTE_RES := preload("res://common/palettes/palette_fire.tres")
const OCCLUSION_RAYS := 64
const EXPLOSION_MAX_RADIUS := 64.0

@export_group("Contracts")
@export var timing: VFXTiming = DEFAULT_TIMING_RES
@export var default_palette: VfxPalette = DEFAULT_PALETTE_RES
@export var default_seed: int = 1

@export_group("Timeline")
@export var launch_duration: float = 0.20
@export var detach_duration: float = 0.09
@export var max_lifetime: float = 5.0
@export var flash_duration: float = 0.055
@export var explode_duration: float = 0.52

@export_group("Movement & Collision")
@export var launch_expand_speed: float = 210.0
@export var flight_speed: float = 235.0
@export var max_flight_distance: float = 960.0
@export var retracted_nozzle_x: float = -14.0
@export var launch_radius: float = 6.0
@export var flight_radius: float = 16.0
@export var auto_launch: bool = true

@export_group("PointLight2D Flicker")
@export var light_flicker_fps: float = 16.0
@export var base_light_energy: float = 1.45
@export var impact_light_energy: float = 2.55
@export var base_light_scale: float = 1.90

@export_group("Forging Sparks")
@export var min_forging_sparks: int = 4
@export var max_forging_sparks: int = 6
@export var forging_spark_speed_min: float = 175.0
@export var forging_spark_speed_max: float = 315.0

@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var fire_light: PointLight2D = $FireLight
@onready var visual_sync: RemoteTransform2D = $VisualSync

var _state: State = State.LAUNCHING
var _direction: Vector2 = Vector2.RIGHT
var _origin_pos: Vector2 = Vector2.ZERO
var _launch_end_nozzle_x: float = -52.0
var _jet_retracted: bool = false
var _caster: Node = null
var _vfx_layer: PixelVFXLayer = null
var _visual: GreatFireballVisual = null
var _launched: bool = false
var _elapsed: float = 0.0
var _explode_elapsed: float = 0.0
var _despawn_elapsed: float = 0.0
var _flicker_accum: float = 0.0
var _cleanup_delay: float = 0.95
var _despawn_delay: float = 0.70
var _last_impact_pos: Vector2 = Vector2.ZERO
var _last_impact_normal: Vector2 = Vector2.LEFT
var _circle_shape: CircleShape2D = null
var _is_pooled: bool = false
var _activation_gen: int = 0
var _active_seed: int = 1
var _light_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _spark_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _active_palette: VfxPalette = null
var _palette_bands: PackedColorArray = PackedColorArray()
var _light_scale: float = 1.0
var _speed_scale: float = 1.0
var _flip: bool = false
var _has_ground_target: bool = false
var _target_pos: Vector2 = Vector2.ZERO
var _target_dist: float = 0.0
var _has_ground_plane: bool = false
var _ground_y: float = 0.0
var _impact_ground_y: float = 0.0


func _ready() -> void:
	if collision_shape.shape is CircleShape2D:
		_circle_shape = collision_shape.shape.duplicate() as CircleShape2D
		collision_shape.shape = _circle_shape
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if not area_entered.is_connected(_on_area_entered):
		area_entered.connect(_on_area_entered)
	apply_palette(null)
	if _launched:
		_start_sequence()
	elif auto_launch and not get_meta(&"_pool_managed", false):
		if get_parent() == get_tree().root and global_position == Vector2.ZERO:
			global_position = Vector2(80.0, 135.0)
		launch(Vector2.RIGHT)


func _exit_tree() -> void:
	_activation_gen += 1
	if not _is_pooled and is_instance_valid(_visual) and _visual.get_parent() != self:
		if is_instance_valid(visual_sync):
			visual_sync.remote_path = NodePath()
		_visual.queue_free()
		_visual = null


func _physics_process(delta: float) -> void:
	if not _launched:
		return
	var dt: float = delta * _speed_scale
	if dt <= 0.0:
		return
	match _state:
		State.LAUNCHING:
			_process_launching(dt)
		State.FLYING:
			_process_flying(dt)
		State.EXPLODING:
			_process_exploding(dt)
		State.DESPAWNING:
			_process_despawning(dt)


## 返回当前 Act Timing 时序资源（缺失时按默认契约懒加载）
func get_timing() -> VFXTiming:
	if timing == null:
		timing = IMPACT_HELPER.build_default_timing()
	return timing


## 返回当前激活的调色板资源
func get_active_palette() -> VfxPalette:
	return _active_palette


## 数据驱动换肤入口（null 安全：回退 default_palette 防止对象池复用串色）
func apply_palette(palette: VfxPalette) -> void:
	var eff: VfxPalette = palette if palette != null else default_palette
	_active_palette = eff
	_palette_bands = IMPACT_HELPER.sample_palette_bands(eff, 5)
	if eff != null and is_instance_valid(fire_light) and fire_light.enabled:
		eff.apply_to_light(fire_light, _light_scale * _get_palette_energy_ratio())
	if is_instance_valid(_visual):
		_visual.apply_palette(eff)


## 对象池出池激活（完整兼容 VFXPool 标准 params）
func activate_from_pool(data: Dictionary) -> void:
	_is_pooled = true
	_activation_gen += 1
	var spawn_pos: Vector2 = data.get("position", global_position) as Vector2
	var raw_dir: Vector2 = data.get("direction", Vector2.RIGHT) as Vector2
	_direction = raw_dir.normalized() if raw_dir.length_squared() > 0.0 else Vector2.RIGHT
	_caster = data.get("caster", null) as Node
	_vfx_layer = data.get("vfx_layer", null) as PixelVFXLayer
	if data.has("timing") and data["timing"] is VFXTiming:
		timing = data["timing"] as VFXTiming
	_light_scale = maxf(float(data["light_scale"]), 0.0) if data.has("light_scale") else 1.0
	_speed_scale = maxf(float(data["speed_scale"]), 0.0) if data.has("speed_scale") else 1.0
	_flip = bool(data["flip"]) if data.has("flip") else false
	_active_seed = VFXSeed.resolve_seed(data, default_seed)
	_has_ground_target = data.has("target_pos")
	_target_pos = data["target_pos"] as Vector2 if _has_ground_target else Vector2.ZERO
	_has_ground_plane = data.has("ground_y") or _has_ground_target
	_ground_y = float(data["ground_y"]) if data.has("ground_y") else (_target_pos.y if _has_ground_target else 0.0)
	apply_palette(IMPACT_HELPER.resolve_palette_from_params(data, default_palette))
	var passed_visual: GreatFireballVisual = data.get("visual", null) as GreatFireballVisual
	if is_instance_valid(passed_visual):
		_visual = passed_visual
	_begin_launch_sequence(spawn_pos, true)


## 对象池入池休眠（清理延迟回调代数、灯光、碰撞与视觉句柄）
func deactivate_to_pool() -> void:
	_activation_gen += 1
	_launched = false
	_state = State.LAUNCHING
	_caster = null
	_vfx_layer = null
	_elapsed = 0.0
	_explode_elapsed = 0.0
	_despawn_elapsed = 0.0
	_flicker_accum = 0.0
	_light_scale = 1.0
	_speed_scale = 1.0
	_flip = false
	_has_ground_target = false
	_has_ground_plane = false
	_target_dist = 0.0
	_ground_y = 0.0
	_impact_ground_y = 0.0
	if is_instance_valid(fire_light):
		fire_light.enabled = false
	set_deferred(&"monitoring", false)
	set_deferred(&"monitorable", false)
	if is_instance_valid(collision_shape):
		collision_shape.set_deferred(&"disabled", true)
	if is_instance_valid(visual_sync):
		visual_sync.remote_path = NodePath()
	if is_instance_valid(_visual):
		var vis: GreatFireballVisual = _visual
		_visual = null
		if vis.get_parent() != self:
			VFXPool.recycle(vis)
		else:
			vis.deactivate_to_pool()
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED


## 对外非池化发射入口（保留与既有调用方的完全兼容）
func launch(
	dir: Vector2, caster: Node = null, vfx_layer: PixelVFXLayer = null,
	palette: VfxPalette = null, seed_override: int = -1
) -> void:
	_direction = dir.normalized() if dir.length_squared() > 0.0 else Vector2.RIGHT
	_caster = caster
	_vfx_layer = vfx_layer
	if seed_override > 0:
		_active_seed = seed_override
	if palette != null:
		apply_palette(palette)
	_launched = true
	if is_node_ready():
		_start_sequence()


func trigger_explosion(hit_target: Node) -> void:
	if _state == State.EXPLODING or _state == State.DESPAWNING:
		return
	_state = State.EXPLODING
	_explode_elapsed = 0.0
	set_deferred(&"monitoring", false)
	set_deferred(&"monitorable", false)

	var space_state: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var exclude: Array[RID] = IMPACT_HELPER.build_exclude_rids(self, _caster)
	if hit_target == null and _has_ground_target:
		_last_impact_pos = _target_pos; _last_impact_normal = Vector2.UP; _impact_ground_y = _ground_y
	else:
		var impact: Dictionary = IMPACT_HELPER.probe_impact_surface(space_state, global_position, _direction, flight_radius, exclude, hit_target)
		_last_impact_pos = impact["position"] as Vector2; _last_impact_normal = impact["normal"] as Vector2
		_impact_ground_y = (hit_target as Node2D).global_position.y if (_has_ground_plane and hit_target is Area2D) else _ground_y
	global_position = _last_impact_pos; rotation = 0.0
	if is_instance_valid(_visual):
		_visual.global_position = global_position; _visual.rotation = 0.0
		if visual_sync.remote_path != NodePath(): visual_sync.force_update_cache()
		var occ: PackedFloat32Array = IMPACT_HELPER.sample_explosion_occlusion(space_state, _last_impact_pos, exclude, EXPLOSION_MAX_RADIUS, OCCLUSION_RAYS, _has_ground_plane, _impact_ground_y)
		_visual.trigger_explosion(_last_impact_normal, occ)

	call_deferred(&"_spawn_forging_sparks", _activation_gen)
	fire_light.color = _band_color(4)
	fire_light.energy = impact_light_energy * _get_palette_energy_ratio() * _light_scale
	fire_light.texture_scale = base_light_scale * 1.32
	_emit_cue_by_tag(&"impact")
	exploded.emit(_last_impact_pos, hit_target)


func _begin_launch_sequence(spawn_pos: Vector2, is_pooled_activation: bool) -> void:
	var t_res: VFXTiming = get_timing()
	launch_duration = maxf(t_res.windup, 0.01)
	explode_duration = maxf(t_res.duration, 0.05)
	light_flicker_fps = maxf(float(t_res.fps), 1.0)
	_light_rng = VFXSeed.create_rng(_active_seed, &"light_flicker")
	_spark_rng = VFXSeed.create_rng(_active_seed, &"forging_sparks")

	_state = State.LAUNCHING
	_elapsed = 0.0
	_explode_elapsed = 0.0
	_despawn_elapsed = 0.0
	_flicker_accum = 0.0
	_jet_retracted = false
	_launch_end_nozzle_x = -10.0
	_last_impact_pos = Vector2.ZERO
	_last_impact_normal = Vector2.LEFT
	_launched = true

	_origin_pos = spawn_pos
	_target_dist = _origin_pos.distance_to(_target_pos) if _has_ground_target else 0.0
	rotation = _direction.angle()
	scale = Vector2.ONE
	global_position = _origin_pos + _direction * 10.0
	if _circle_shape != null:
		_circle_shape.radius = launch_radius

	_ensure_visual()
	if visual_sync.remote_path != NodePath():
		visual_sync.force_update_cache()
	_visual.activate_from_pool({
		"position": global_position, "rotation": rotation, "nozzle_x": -10.0,
		"palette": _active_palette, "seed": _active_seed, "light_scale": _light_scale,
		"speed_scale": _speed_scale, "flip": _flip, "anim_fps": float(t_res.fps),
	})
	_emit_cue_by_tag(&"cast")

	if is_pooled_activation:
		visible = true
		process_mode = Node.PROCESS_MODE_INHERIT
		collision_shape.set_deferred(&"disabled", false)
		set_deferred(&"monitoring", true)
		set_deferred(&"monitorable", true)
		fire_light.enabled = false
		call_deferred(&"_enable_launch_light", _activation_gen)
	else:
		collision_shape.disabled = false
		monitoring = true
		monitorable = true
		_enable_launch_light(_activation_gen)


func _enable_launch_light(gen: int) -> void:
	if gen != _activation_gen or not _launched or _state != State.LAUNCHING: return
	fire_light.color = _band_color(3)
	fire_light.energy = base_light_energy * 0.45 * _get_palette_energy_ratio() * _light_scale
	fire_light.texture_scale = base_light_scale * 0.55
	fire_light.enabled = true

func _finish_lifecycle() -> void:
	if _is_pooled: pool_finished.emit(self)
	else: queue_free()


func _bind_visual_sync(target: GreatFireballVisual) -> void:
	if is_instance_valid(target) and target.get_parent() != self:
		visual_sync.use_global_coordinates = true
		visual_sync.update_position = true
		visual_sync.update_rotation = true
		visual_sync.update_scale = false
		visual_sync.remote_path = visual_sync.get_path_to(target)
	else:
		visual_sync.remote_path = NodePath()


func _ensure_visual() -> void:
	if not is_instance_valid(_visual):
		var target_layer: PixelVFXLayer = _vfx_layer
		if not is_instance_valid(target_layer):
			target_layer = get_tree().get_first_node_in_group(&"pixel_vfx_layer") as PixelVFXLayer
		if is_instance_valid(target_layer):
			_visual = target_layer.spawn_vfx(VISUAL_SCENE, global_position, rotation) as GreatFireballVisual
		else:
			_visual = VISUAL_SCENE.instantiate() as GreatFireballVisual
			add_child(_visual)
	_bind_visual_sync(_visual)
	var recovery_pad: float = maxf(get_timing().recovery, 0.12)
	_cleanup_delay = maxf(explode_duration + recovery_pad * 0.5, _visual.get_max_explosion_particle_lifetime() + 0.12)


func _start_sequence() -> void:
	_activation_gen += 1
	_begin_launch_sequence(global_position, false)


func _process_launching(delta: float) -> void:
	_elapsed += delta
	var t: float = clampf(_elapsed / maxf(launch_duration, 0.001), 0.0, 1.0)
	var ease_t: float = 1.0 - pow(1.0 - t, 2.0)
	global_position += _direction * lerpf(launch_expand_speed, flight_speed, t) * delta
	if _has_ground_target and (global_position - _origin_pos).dot(_direction) >= _target_dist:
		trigger_explosion(null); return
	var local_nozzle_x: float = clampf(-(global_position - _origin_pos).dot(_direction), -98.0, -10.0)
	_launch_end_nozzle_x = local_nozzle_x
	if _circle_shape != null:
		_circle_shape.radius = lerpf(launch_radius, flight_radius, ease_t)
	if is_instance_valid(_visual):
		_visual.update_launch(ease_t, local_nozzle_x, 1.0 - smoothstep(0.75, 1.0, t) * 0.15)
	_update_active_light_flicker(delta, lerpf(0.55, 1.0, ease_t))
	if _elapsed >= launch_duration:
		_state = State.FLYING
		if _circle_shape != null:
			_circle_shape.radius = flight_radius
		if is_instance_valid(_visual):
			_visual.enter_flight(local_nozzle_x, 0.85)


func _process_flying(delta: float) -> void:
	_elapsed += delta
	global_position += _direction * flight_speed * delta
	if _has_ground_target and (global_position - _origin_pos).dot(_direction) >= _target_dist:
		trigger_explosion(null); return
	if not _jet_retracted and is_instance_valid(_visual):
		var retract_t: float = clampf((_elapsed - launch_duration) / maxf(detach_duration, 0.001), 0.0, 1.0)
		var jet_pres: float = 0.0 if retract_t >= 1.0 else pow(1.0 - retract_t, 1.5) * 0.85
		var local_nozzle_x: float = retracted_nozzle_x if retract_t >= 1.0 else lerpf(_launch_end_nozzle_x, retracted_nozzle_x, retract_t)
		if retract_t >= 1.0:
			_jet_retracted = true
		_visual.update_flight_tail(jet_pres, local_nozzle_x)
	_update_active_light_flicker(delta, 1.0)
	var dynamic_max_dist: float = maxf(max_flight_distance, get_viewport_rect().size.x + 160.0)
	if _elapsed >= max_lifetime or global_position.distance_to(_origin_pos) >= dynamic_max_dist:
		_start_silent_despawn()


func _start_silent_despawn() -> void:
	if _state == State.EXPLODING or _state == State.DESPAWNING:
		return
	_state = State.DESPAWNING
	_despawn_elapsed = 0.0
	set_deferred(&"monitoring", false)
	set_deferred(&"monitorable", false)
	fire_light.enabled = false
	_despawn_delay = (_visual.stop_silently() + 0.10) if is_instance_valid(_visual) else 0.0


func _process_despawning(delta: float) -> void:
	_despawn_elapsed += delta
	if _despawn_elapsed >= _despawn_delay:
		_finish_lifecycle()


func _process_exploding(delta: float) -> void:
	_explode_elapsed += delta
	var is_flashing: bool = _explode_elapsed < flash_duration
	var exp_t: float = clampf(_explode_elapsed / maxf(explode_duration, 0.001), 0.0, 1.0)
	if is_instance_valid(_visual):
		_visual.update_explosion(exp_t, is_flashing)
	var energy_mult: float = _get_palette_energy_ratio() * _light_scale
	if is_flashing:
		fire_light.color = _band_color(4)
		fire_light.energy = impact_light_energy * energy_mult
		fire_light.texture_scale = base_light_scale * 1.32
	elif exp_t < 1.0:
		var stepped_decay: float = floorf((1.0 - exp_t) * 5.0) / 5.0
		fire_light.energy = base_light_energy * 1.35 * energy_mult * stepped_decay
		fire_light.texture_scale = lerpf(base_light_scale * 1.25, base_light_scale * 0.78, exp_t)
		fire_light.color = _band_color(3) if exp_t < 0.30 else (_band_color(2) if exp_t < 0.65 else _band_color(1))
	else:
		fire_light.enabled = false
	if _explode_elapsed >= _cleanup_delay:
		_finish_lifecycle()


func _update_active_light_flicker(delta: float, intensity_mult: float) -> void:
	_flicker_accum += delta
	var step_interval: float = 1.0 / maxf(light_flicker_fps, 1.0)
	if _flicker_accum < step_interval:
		return
	_flicker_accum -= step_interval
	var energy_levels: Array[float] = [0.85, 1.0, 1.18]
	var pick: float = energy_levels[_light_rng.randi() % energy_levels.size()]
	fire_light.energy = base_light_energy * intensity_mult * _get_palette_energy_ratio() * _light_scale * pick
	fire_light.texture_scale = base_light_scale * intensity_mult * (0.94 + 0.06 * float(_light_rng.randi() % 3))
	fire_light.color = _band_color(3) if (_light_rng.randi() % 3 != 0) else _band_color(2)


func _spawn_forging_sparks(gen: int) -> void:
	if gen != _activation_gen or not _launched:
		return
	var host: Node = get_parent()
	if not is_instance_valid(host):
		return
	var target_layer: PixelVFXLayer = _vfx_layer if is_instance_valid(_vfx_layer) else get_tree().get_first_node_in_group(&"pixel_vfx_layer") as PixelVFXLayer
	IMPACT_HELPER.spawn_forging_sparks(host, _last_impact_pos, _last_impact_normal, _spark_rng, _active_seed, min_forging_sparks, max_forging_sparks, forging_spark_speed_min, forging_spark_speed_max, _active_palette, _light_scale, _speed_scale, _is_pooled, target_layer, FORGING_SPARK_SCENE, FORGING_SPARK_VISUAL_SCENE, _has_ground_plane, _impact_ground_y)


func _emit_cue_by_tag(cue_tag: StringName) -> void:
	for cue in get_timing().get_sorted_hits():
		if cue.tag == cue_tag:
			hit_cue_requested.emit(cue)
			return


func _get_palette_energy_ratio() -> float:
	if _active_palette == null:
		return 1.0
	var glow_w: float = clampf(_active_palette.glow_intensity / 2.2, 0.55, 1.35)
	return clampf((_active_palette.light_energy / 1.45) * glow_w, 0.20, 3.0)


func _band_color(idx: int) -> Color:
	if _palette_bands.is_empty():
		return _active_palette.light_color if _active_palette != null else Color.WHITE
	return _palette_bands[clampi(idx, 0, _palette_bands.size() - 1)]


func _on_body_entered(body: Node2D) -> void:
	if is_instance_valid(_caster) and (body == _caster or _caster.is_ancestor_of(body)): return
	trigger_explosion(body)

func _on_area_entered(area: Area2D) -> void:
	if is_instance_valid(_caster) and (area == _caster or _caster.is_ancestor_of(area)): return
	trigger_explosion(area)
