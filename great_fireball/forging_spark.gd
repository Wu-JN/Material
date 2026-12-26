class_name ForgingSpark
extends CharacterBody2D

## 每次与地形/墙壁发生明显弹性碰撞时发出
signal bounced(bounce_pos: Vector2, normal: Vector2)

const VISUAL_SCENE := preload("res://great_fireball/forging_spark_visual.tscn")

const COL_CORE := Color("#FFF7D6")
const COL_YELLOW := Color("#FFCC33")
const COL_ORANGE := Color("#FF661A")

@export var gravity: float = 430.0
@export var air_drag: float = 0.55
@export var bounce_restitution: float = 0.58
@export var bounce_tangent_friction: float = 0.82
@export var lifetime: float = 1.0
@export var base_light_energy: float = 0.70

@onready var spark_light: PointLight2D = $SparkLight

var _vfx_layer: PixelVFXLayer = null
var _visual: ForgingSparkVisual = null
var _elapsed: float = 0.0
var _launched: bool = false
var _light_pulse: float = 0.0


func _ready() -> void:
	if _launched:
		_setup_visual()


func _exit_tree() -> void:
	if is_instance_valid(_visual) and _visual.get_parent() != self:
		_visual.queue_free()
		_visual = null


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


func _setup_visual() -> void:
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

	_visual.update_spark(global_position, velocity, 0.0, 0.0)
	spark_light.enabled = true
	spark_light.color = COL_CORE
	spark_light.energy = base_light_energy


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
		queue_free()
