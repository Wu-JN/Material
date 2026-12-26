class_name ForgingSpark
extends CharacterBody2D

## 每次与地形/墙壁发生明显弹性碰撞时发出
signal bounced(bounce_pos: Vector2, normal: Vector2)
## 熄灭后通知 VFXPool 自动回收
signal pool_finished(node: Node)

const VISUAL_SCENE := preload("./forging_spark_visual.tscn")

const COL_CORE := Color("#FFF7D6")
const COL_YELLOW := Color("#FFCC33")
const COL_ORANGE := Color("#FF661A")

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


func _ready() -> void:
	_default_lifetime = lifetime
	if _launched:
		_setup_visual()


func _exit_tree() -> void:
	if not _is_pooled and is_instance_valid(_visual) and _visual.get_parent() != self:
		_visual.queue_free()
		_visual = null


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
	_elapsed = 0.0
	_light_pulse = 0.0
	_launched = true

	var passed_visual: ForgingSparkVisual = data.get("visual", null) as ForgingSparkVisual
	if is_instance_valid(passed_visual):
		_visual = passed_visual
		_visual.activate_from_pool({
			"position": global_position,
			"velocity": velocity,
		})
	else:
		_ensure_visual()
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
	_vfx_layer = null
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


## 启动独立物理火星（主世界做碰撞反弹，纯视觉节点放进 PixelVFXLayer 防止斜像素）
func launch(initial_velocity: Vector2, vfx_layer: PixelVFXLayer = null, life_sec: float = -1.0) -> void:
	velocity = initial_velocity
	_vfx_layer = vfx_layer
	if life_sec > 0.0:
		lifetime = life_sec
	_elapsed = 0.0
	_light_pulse = 0.0
	_launched = true
	if is_node_ready():
		_setup_visual()


func _ensure_visual() -> void:
	if is_instance_valid(_visual):
		return

	var target_layer := _vfx_layer
	if not is_instance_valid(target_layer):
		target_layer = get_tree().get_first_node_in_group(&"pixel_vfx_layer") as PixelVFXLayer

	if is_instance_valid(target_layer):
		_visual = target_layer.spawn_vfx(VISUAL_SCENE, Vector2.ZERO, 0.0) as ForgingSparkVisual
	else:
		_visual = VISUAL_SCENE.instantiate() as ForgingSparkVisual
		add_child(_visual)


func _reset_spark_light() -> void:
	spark_light.color = COL_CORE
	spark_light.energy = base_light_energy
	spark_light.enabled = true


func _setup_visual() -> void:
	if is_instance_valid(_visual):
		return
	_ensure_visual()
	_visual.update_spark(global_position, velocity, 0.0, 0.0)
	_reset_spark_light()


func _physics_process(delta: float) -> void:
	if not _launched:
		return

	_elapsed += delta
	var life_ratio := clampf(_elapsed / maxf(lifetime, 0.01), 0.0, 1.0)

	# 真实重力与空气阻力
	velocity.y += gravity * delta
	velocity *= maxf(1.0 - air_drag * delta, 0.0)

	var collision := move_and_collide(velocity * delta)
	if collision:
		var normal := collision.get_normal()
		var vn := velocity.dot(normal)
		var vt := velocity - normal * vn

		# 贴地低速滑行时抑制抖动
		if absf(vn) <= 22.0 and normal.y < -0.5:
			velocity = vt * (bounce_tangent_friction * 0.96)
		else:
			var reflected := vt * bounce_tangent_friction - normal * vn * bounce_restitution
			reflected = reflected.rotated(randf_range(-0.08, 0.08))
			velocity = reflected
			if absf(vn) > 35.0:
				_light_pulse = 0.08
				if is_instance_valid(_visual):
					_visual.trigger_bounce_flash(collision.get_position())
				bounced.emit(collision.get_position(), normal)

	if is_instance_valid(_visual):
		_visual.update_spark(global_position, velocity, life_ratio, delta)

	# 更新随动小光源（反弹瞬间微亮脉冲，末段冷却熄灭）
	if _light_pulse > 0.0:
		_light_pulse = maxf(_light_pulse - delta, 0.0)
	var cool_mult := 1.0 - life_ratio
	if life_ratio < 0.35:
		spark_light.color = COL_CORE
	elif life_ratio < 0.72:
		spark_light.color = COL_YELLOW
	else:
		spark_light.color = COL_ORANGE
	spark_light.energy = base_light_energy * maxf(cool_mult, 0.0) + (0.45 if _light_pulse > 0.0 else 0.0)

	if _elapsed >= lifetime:
		spark_light.enabled = false
		if _is_pooled:
			pool_finished.emit(self)
		else:
			queue_free()
