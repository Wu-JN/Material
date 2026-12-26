extends Node2D

const FIREBALL_SCENE := preload("./great_fireball.tscn")
const FIREBALL_VISUAL_SCENE := preload("./great_fireball_visual.tscn")
const FORGING_SPARK_SCENE := preload("./forging_spark.tscn")
const FORGING_SPARK_VISUAL_SCENE := preload("./forging_spark_visual.tscn")

@onready var camera: Camera2D = $Camera2D
@onready var vfx_layer: PixelVFXLayer = $PixelVFXLayer
@onready var mouth_marker: Marker2D = $MouthMarker
@onready var target_wall: StaticBody2D = $TargetWall
@onready var wall_collision: CollisionShape2D = $TargetWall/CollisionShape2D
@onready var wall_visual: Node2D = $TargetWall/WallVisual
@onready var status_label: Label = $UI/StatusLabel

var _wall_enabled: bool = true
var _shake_time: float = 0.0
var _shake_duration: float = 0.26
var _shake_amplitude: float = 9.0
var _base_cam_pos: Vector2 = Vector2(240.0, 135.0)
var _auto_cast_enabled: bool = true


func _ready() -> void:
	_base_cam_pos = camera.position
	_update_status_label()

	# 注册主世界容器并预热豪火球与打铁火星对象池
	VFXPool.register_world_root(self)
	VFXPool.prewarm(FIREBALL_SCENE, 4, false)
	VFXPool.prewarm(FIREBALL_VISUAL_SCENE, 4, true)
	VFXPool.prewarm(FORGING_SPARK_SCENE, 16, false)
	VFXPool.prewarm(FORGING_SPARK_VISUAL_SCENE, 16, true)

	# 自动演示发射 1 发火球，按 F5 即可立刻看到完整效果
	if _auto_cast_enabled:
		var timer := get_tree().create_timer(0.35)
		timer.timeout.connect(func() -> void:
			if is_inside_tree() and _auto_cast_enabled:
				cast_fireball(Vector2.RIGHT)
		)


func _process(delta: float) -> void:
	if _shake_time > 0.0:
		_shake_time = maxf(_shake_time - delta, 0.0)
		var falloff := _shake_time / _shake_duration
		var amp := _shake_amplitude * falloff
		var ox := roundf(randf_range(-amp, amp))
		var oy := roundf(randf_range(-amp, amp))
		camera.position = _base_cam_pos + Vector2(ox, oy)
		camera.force_update_scroll()
	elif camera.position != _base_cam_pos:
		camera.position = _base_cam_pos
		camera.force_update_scroll()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE or event.is_action_pressed("ui_accept"):
			cast_fireball(Vector2.RIGHT)
		elif event.keycode == KEY_W:
			set_wall_enabled(not _wall_enabled)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var aim := get_global_mouse_position() - mouth_marker.global_position
		cast_fireball(aim if aim.length_squared() > 1.0 else Vector2.RIGHT)


func cast_fireball(dir: Vector2 = Vector2.RIGHT) -> GreatFireball:
	var fb: GreatFireball = VFXPool.spawn_paired(
		FIREBALL_SCENE,
		FIREBALL_VISUAL_SCENE,
		mouth_marker.global_position,
		dir,
		{
			"caster": self,
			"vfx_layer": vfx_layer,
		}
	) as GreatFireball
	if is_instance_valid(fb) and not fb.exploded.is_connected(_on_fireball_exploded):
		fb.exploded.connect(_on_fireball_exploded)
	return fb


func set_wall_enabled(enabled: bool) -> void:
	_wall_enabled = enabled
	wall_collision.set_deferred("disabled", not enabled)
	wall_visual.visible = enabled
	_update_status_label()


func _on_fireball_exploded(_hit_pos: Vector2, _hit_target: Node) -> void:
	_shake_time = _shake_duration


func _update_status_label() -> void:
	var wall_text := "ON" if _wall_enabled else "OFF"
	status_label.text = "[Space / Click] Cast (SubViewport VFX)  |  [W] Wall: %s" % wall_text
