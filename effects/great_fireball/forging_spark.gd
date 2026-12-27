class_name ForgingSpark
extends CharacterBody2D

## 每次与地形/墙壁发生明显弹性碰撞时发出
signal bounced(bounce_pos: Vector2, normal: Vector2)
## 熄灭后通知 VFXPool 自动回收
signal pool_finished(node: Node)

const VISUAL_SCENE := preload("./forging_spark_visual.tscn")
const IMPACT_HELPER := preload("./great_fireball_impact.gd")
const DEFAULT_PALETTE_RES := preload("res://common/palettes/palette_fire.tres")

@export var default_palette: VfxPalette = DEFAULT_PALETTE_RES
@export var default_seed: int = 1
@export var gravity: float = 430.0
@export var air_drag: float = 0.55
@export var bounce_restitution: float = 0.58
@export var bounce_tangent_friction: float = 0.82
@export var lifetime: float = 1.0
@export var base_light_energy: float = 0.70

@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var spark_light: PointLight2D = $SparkLight

var _vfx_layer: PixelVFXLayer = null
var _visual: ForgingSparkVisual = null
var _elapsed: float = 0.0
var _launched: bool = false
var _light_pulse: float = 0.0
var _is_pooled: bool = false
var _default_lifetime: float = 1.0
var _active_palette: VfxPalette = null
var _palette_bands: PackedColorArray = PackedColorArray()
var _effective_gravity: float = 430.0
var _light_scale: float = 1.0
var _speed_scale: float = 1.0
var _active_seed: int = 1
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _has_ground_plane: bool = false
var _ground_y: float = 0.0


func _ready() -> void:
	_default_lifetime = lifetime
	_effective_gravity = gravity
	apply_palette(null)
	if _launched:
		_setup_visual()


func _exit_tree() -> void:
	if not _is_pooled and is_instance_valid(_visual) and _visual.get_parent() != self:
		_visual.queue_free()
		_visual = null


## 数据驱动换肤入口（null 安全：回退 default_palette 防止对象池复用串色）
func apply_palette(palette: VfxPalette) -> void:
	var eff: VfxPalette = palette if palette != null else default_palette
	_active_palette = eff
	_palette_bands = IMPACT_HELPER.sample_palette_bands(eff, 5)
	if eff != null and eff.override_particle_gravity:
		_effective_gravity = gravity + clampf(eff.particle_gravity_y, -80.0, 260.0) * 0.35
	else:
		_effective_gravity = gravity
	if is_instance_valid(_visual):
		_visual.apply_palette(eff, _light_scale)


func activate_from_pool(data: Dictionary) -> void:
	_is_pooled = true
	var spawn_pos: Vector2 = data.get("position", global_position) as Vector2
	var dir: Vector2 = data.get("direction", Vector2.UP) as Vector2
	var init_vel: Vector2 = data.get("velocity", dir * 200.0) as Vector2

	global_position = spawn_pos
	rotation = 0.0
	scale = Vector2.ONE
	velocity = init_vel
	lifetime = float(data.get("lifetime", _default_lifetime))
	_vfx_layer = data.get("vfx_layer", null) as PixelVFXLayer
	_light_scale = maxf(float(data["light_scale"]), 0.0) if data.has("light_scale") else 1.0
	_speed_scale = maxf(float(data["speed_scale"]), 0.0) if data.has("speed_scale") else 1.0
	_active_seed = VFXSeed.resolve_seed(data, default_seed)
	_rng = VFXSeed.create_rng(_active_seed, &"bounce")
	_has_ground_plane = data.has("ground_y")
	_ground_y = float(data["ground_y"]) if _has_ground_plane else 0.0
	var pal: VfxPalette = IMPACT_HELPER.resolve_palette_from_params(data, default_palette)
	apply_palette(pal)

	_elapsed = 0.0
	_light_pulse = 0.0
	_launched = true

	var passed_visual: ForgingSparkVisual = data.get("visual", null) as ForgingSparkVisual
	if is_instance_valid(passed_visual):
		_visual = passed_visual
		_visual.activate_from_pool({
			"position": global_position,
			"velocity": velocity,
			"palette": _active_palette,
			"light_scale": _light_scale,
		})
	else:
		_ensure_visual()
		_visual.apply_palette(_active_palette, _light_scale)
		_visual.update_spark(global_position, velocity, 0.0, 0.0)

	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	if is_instance_valid(collision_shape):
		collision_shape.set_deferred(&"disabled", false)
	_reset_spark_light()


func deactivate_to_pool() -> void:
	_launched = false
	velocity = Vector2.ZERO
	_elapsed = 0.0
	_light_pulse = 0.0
	_light_scale = 1.0
	_speed_scale = 1.0
	_has_ground_plane = false
	_ground_y = 0.0
	_effective_gravity = gravity
	_vfx_layer = null
	if is_instance_valid(spark_light):
		spark_light.enabled = false
	if is_instance_valid(collision_shape):
		collision_shape.set_deferred(&"disabled", true)

	if is_instance_valid(_visual):
		var vis: ForgingSparkVisual = _visual
		_visual = null
		if vis.get_parent() != self:
			VFXPool.recycle(vis)
		else:
			vis.deactivate_to_pool()

	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED


## 启动独立物理火星/水珠（主世界做碰撞反弹，纯视觉节点放进 PixelVFXLayer 防止斜像素）
func launch(
	initial_velocity: Vector2,
	vfx_layer: PixelVFXLayer = null,
	life_sec: float = -1.0,
	seed_override: int = -1,
	light_scale_val: float = 1.0,
	speed_scale_val: float = 1.0,
	has_ground_plane: bool = false,
	ground_y_val: float = 0.0
) -> void:
	velocity = initial_velocity
	_vfx_layer = vfx_layer
	if life_sec > 0.0:
		lifetime = life_sec
	if seed_override > 0:
		_active_seed = seed_override
	_rng = VFXSeed.create_rng(_active_seed, &"bounce")
	_light_scale = maxf(light_scale_val, 0.0)
	_speed_scale = maxf(speed_scale_val, 0.0)
	_has_ground_plane = has_ground_plane
	_ground_y = ground_y_val
	_elapsed = 0.0
	_light_pulse = 0.0
	_launched = true
	if is_node_ready():
		_setup_visual()


func _physics_process(delta: float) -> void:
	if not _launched:
		return
	var dt: float = delta * _speed_scale
	if dt <= 0.0:
		return

	_elapsed += dt
	var life_ratio: float = clampf(_elapsed / maxf(lifetime, 0.01), 0.0, 1.0)

	velocity.y += _effective_gravity * dt
	velocity *= maxf(1.0 - air_drag * dt, 0.0)

	var collision: KinematicCollision2D = move_and_collide(velocity * dt)
	if collision != null:
		_apply_bounce(collision.get_normal(), collision.get_position())
	elif _has_ground_plane and global_position.y >= _ground_y and velocity.y > 0.0:
		global_position.y = _ground_y
		_apply_bounce(Vector2.UP, global_position)

	if is_instance_valid(_visual):
		_visual.update_spark(global_position, velocity, life_ratio, dt)

	if _light_pulse > 0.0:
		_light_pulse = maxf(_light_pulse - dt, 0.0)
	var cool_mult: float = 1.0 - life_ratio
	var energy_ratio: float = _get_palette_energy_ratio() * _light_scale
	if life_ratio < 0.35:
		spark_light.color = _band_color(4)
	elif life_ratio < 0.72:
		spark_light.color = _band_color(3)
	else:
		spark_light.color = _band_color(2)
	spark_light.energy = base_light_energy * energy_ratio * maxf(cool_mult, 0.0) + (0.45 * energy_ratio if _light_pulse > 0.0 else 0.0)

	if _elapsed >= lifetime:
		spark_light.enabled = false
		if _is_pooled:
			pool_finished.emit(self)
		else:
			queue_free()


func _apply_bounce(normal: Vector2, hit_pos: Vector2) -> void:
	var vn: float = velocity.dot(normal)
	var vt: Vector2 = velocity - normal * vn
	if absf(vn) <= 22.0 and normal.y < -0.5:
		velocity = vt * (bounce_tangent_friction * 0.96)
		return
	var reflected: Vector2 = vt * bounce_tangent_friction - normal * vn * bounce_restitution
	velocity = reflected.rotated(_rng.randf_range(-0.08, 0.08))
	if absf(vn) > 35.0:
		_light_pulse = 0.08
		if is_instance_valid(_visual):
			_visual.trigger_bounce_flash(hit_pos)
		bounced.emit(hit_pos, normal)


func _ensure_visual() -> void:
	if is_instance_valid(_visual):
		return
	var target_layer: PixelVFXLayer = _vfx_layer
	if not is_instance_valid(target_layer):
		target_layer = get_tree().get_first_node_in_group(&"pixel_vfx_layer") as PixelVFXLayer
	if is_instance_valid(target_layer):
		_visual = target_layer.spawn_vfx(VISUAL_SCENE, Vector2.ZERO, 0.0) as ForgingSparkVisual
	else:
		_visual = VISUAL_SCENE.instantiate() as ForgingSparkVisual
		add_child(_visual)


func _reset_spark_light() -> void:
	spark_light.color = _band_color(4)
	spark_light.energy = base_light_energy * _get_palette_energy_ratio() * _light_scale
	spark_light.enabled = true


func _setup_visual() -> void:
	if is_instance_valid(_visual):
		return
	_ensure_visual()
	_visual.apply_palette(_active_palette, _light_scale)
	_visual.update_spark(global_position, velocity, 0.0, 0.0)
	_reset_spark_light()


func _get_palette_energy_ratio() -> float:
	if _active_palette == null:
		return 1.0
	return clampf(_active_palette.light_energy / 1.4, 0.2, 3.0)


func _band_color(idx: int) -> Color:
	if _palette_bands.is_empty():
		return _active_palette.light_color if _active_palette != null else Color.WHITE
	return _palette_bands[clampi(idx, 0, _palette_bands.size() - 1)]
