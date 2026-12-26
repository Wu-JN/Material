class_name ExplosionLogic
extends Node2D

## 惠惠「爆裂魔法（Explosion）」主世界逻辑控制器
## 管理 4 阶段确定性浮点状态机、引爆帧瞬时范围判定、顶层后处理与舞台信号请求。
signal pool_finished(node: Node)
signal phase_changed(phase: int)
signal atmosphere_darken_requested(target_color: Color, duration: float)
signal camera_zoom_requested(zoom_scale: float, duration: float)
signal camera_shake_requested(intensity: float, duration: float)
signal hitstop_requested(duration: float, time_scale: float)
signal detonation_hit(center: Vector2, radius: float, hit_targets: Array[Node])
signal reset_environment_requested()

enum Phase { IDLE, CHANTING, COLLAPSE, DETONATION, DISSOLVE }

const VISUAL_SCENE: PackedScene = preload("./explosion_visual.tscn")

@export var chant_duration: float = 1.80
@export var collapse_duration: float = 0.40
@export var silence_duration: float = 0.15
@export var impact_duration: float = 0.05
@export var detonation_duration: float = 1.40
@export var dissolve_duration: float = 1.70
@export var blast_radius: float = 96.0
@export var darken_color: Color = Color(0.24, 0.10, 0.22, 1.0)
@export var zoom_out_scale: float = 0.78
@export var shake_intensity: float = 11.0
@export var shake_duration: float = 0.85
@export var hitstop_duration: float = 0.09
@export var hitstop_time_scale: float = 0.04
@export var auto_launch: bool = true

@onready var damage_area: Area2D = $DamageArea
@onready var damage_shape: CollisionShape2D = $DamageArea/CollisionShape2D
@onready var singularity_light: PointLight2D = $SingularityLight
@onready var blast_light: PointLight2D = $BlastLight
@onready var visual_sync: RemoteTransform2D = $VisualSync
@onready var screen_fx: ScreenVFXLayer = $ScreenFXLayer

var _phase: Phase = Phase.IDLE
var _elapsed: float = 0.0
var _active: bool = false
var _needs_env_reset: bool = false
var _silence_entered: bool = false
var _impact_entered: bool = false
var _impact_flip_state: int = 0
var _detonated: bool = false
var _visual: ExplosionVisual = null
var _visual_is_local: bool = false
var _query_circle: CircleShape2D = null

func _ready() -> void:
	_query_circle = (damage_shape.shape.duplicate() as CircleShape2D) if (damage_shape.shape is CircleShape2D) else CircleShape2D.new()
	_query_circle.radius = blast_radius
	damage_shape.shape = _query_circle
	_disable_lights_immediate()
	if is_instance_valid(screen_fx): screen_fx.reset_immediate()
	if auto_launch and not get_meta(&"_pool_managed", false): call_deferred(&"_launch_standalone")

func _exit_tree() -> void:
	_force_cleanup_state()

func _process(delta: float) -> void:
	if not _active: return
	_elapsed += delta
	var t_collapse: float = chant_duration
	var t_silence: float = t_collapse + collapse_duration
	var t_impact: float = t_silence + silence_duration
	var t_detonate: float = t_impact + impact_duration
	var t_dissolve: float = t_detonate + detonation_duration
	var t_end: float = t_dissolve + dissolve_duration

	if _phase == Phase.CHANTING:
		singularity_light.energy = 0.35 + clampf(_elapsed / maxf(chant_duration, 0.01), 0.0, 1.0) * 0.85
		if _elapsed >= t_collapse: _enter_collapse()
	elif _phase == Phase.COLLAPSE:
		if not _silence_entered:
			var cp: float = clampf((_elapsed - t_collapse) / maxf(collapse_duration, 0.01), 0.0, 1.0)
			singularity_light.energy = 1.2 + cp * 1.4
			singularity_light.texture_scale = lerpf(1.6, 0.65, cp)
			if _elapsed >= t_silence: _enter_silence()
		elif not _impact_entered:
			if _elapsed >= t_impact: _enter_impact_frame()
		else:
			var ip: float = clampf((_elapsed - t_impact) / maxf(impact_duration, 0.01), 0.0, 1.0)
			var frame_step: int = 0 if ip < 0.34 else (1 if ip < 0.67 else 2)
			if frame_step != _impact_flip_state:
				_impact_flip_state = frame_step
				screen_fx.set_impact_frame(true, global_position + Vector2(0.0, -8.0), frame_step == 1)
			if _elapsed >= t_detonate: _enter_detonation()
	elif _phase == Phase.DETONATION:
		blast_light.energy = lerpf(3.2, 1.15, clampf((_elapsed - t_detonate) / maxf(detonation_duration, 0.01), 0.0, 1.0))
		if _elapsed >= t_dissolve: _enter_dissolve()
	elif _phase == Phase.DISSOLVE:
		var sp: float = clampf((_elapsed - t_dissolve) / maxf(dissolve_duration, 0.01), 0.0, 1.0)
		blast_light.energy = maxf(0.0, lerpf(1.15, 0.0, sp * 1.6))
		if blast_light.energy <= 0.01: blast_light.enabled = false
		if _elapsed >= t_end: _finish_sequence()

## VFXPool 鸭子类型出池激活
func activate_from_pool(data: Dictionary) -> void:
	if data.has("position"): global_position = data["position"] as Vector2
	rotation = 0.0
	scale = Vector2.ONE
	if data.has("blast_radius"):
		blast_radius = float(data["blast_radius"])
		if _query_circle != null: _query_circle.radius = blast_radius
	_visual = data.get("visual", null) as ExplosionVisual
	_visual_is_local = false
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	_start_sequence()

## VFXPool 鸭子类型入池休眠（全量兜底复位）
func deactivate_to_pool() -> void:
	_force_cleanup_state()
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED

func get_current_phase() -> Phase:
	return _phase

func _launch_standalone() -> void:
	var vis: ExplosionVisual = VISUAL_SCENE.instantiate() as ExplosionVisual
	add_child(vis)
	_visual = vis
	_visual_is_local = true
	_start_sequence()

func _start_sequence() -> void:
	_elapsed = 0.0
	_active = true
	_needs_env_reset = true
	_silence_entered = false
	_impact_entered = false
	_impact_flip_state = 0
	_detonated = false
	_bind_visual_sync()
	if is_instance_valid(_visual): _visual.activate_from_pool({"position": global_position})
	if is_instance_valid(screen_fx): screen_fx.reset_immediate()
	singularity_light.enabled = true
	singularity_light.energy = 0.35
	singularity_light.texture_scale = 1.6
	blast_light.enabled = false
	blast_light.energy = 0.0
	_set_phase(Phase.CHANTING)
	atmosphere_darken_requested.emit(darken_color, minf(1.5, chant_duration))
	camera_zoom_requested.emit(zoom_out_scale, minf(1.7, chant_duration))
	if is_instance_valid(_visual): _visual.begin_chanting()

func _enter_collapse() -> void:
	_set_phase(Phase.COLLAPSE)
	if is_instance_valid(_visual): _visual.begin_collapse(collapse_duration)

func _enter_silence() -> void:
	_silence_entered = true
	singularity_light.energy = 2.8
	singularity_light.texture_scale = 0.52
	if is_instance_valid(_visual): _visual.begin_silence()

func _enter_impact_frame() -> void:
	_impact_entered = true
	_impact_flip_state = 0
	if is_instance_valid(_visual): _visual.begin_impact_core()
	if is_instance_valid(screen_fx): screen_fx.set_impact_frame(true, global_position + Vector2(0.0, -8.0), false)

func _enter_detonation() -> void:
	if _detonated: return
	_detonated = true
	_set_phase(Phase.DETONATION)
	singularity_light.enabled = false
	blast_light.enabled = true
	blast_light.energy = 3.2
	if is_instance_valid(screen_fx):
		screen_fx.set_impact_frame(false)
		screen_fx.trigger_white_flash(0.95, 0.20)
		screen_fx.trigger_shockwave(global_position + Vector2(0.0, -10.0), 0.55, 1.35, 0.045)
	if is_instance_valid(_visual): _visual.begin_detonation()
	_perform_detonation_damage_query()
	hitstop_requested.emit(hitstop_duration, hitstop_time_scale)
	camera_shake_requested.emit(shake_intensity, shake_duration)

func _enter_dissolve() -> void:
	_set_phase(Phase.DISSOLVE)
	if is_instance_valid(_visual): _visual.begin_dissolve(dissolve_duration)
	atmosphere_darken_requested.emit(Color.WHITE, minf(1.3, dissolve_duration * 0.8))
	camera_zoom_requested.emit(1.0, minf(1.4, dissolve_duration * 0.85))

func _finish_sequence() -> void:
	_active = false
	if get_meta(&"_pool_managed", false): pool_finished.emit(self)
	else: deactivate_to_pool()

func _perform_detonation_damage_query() -> void:
	var targets: Array[Node] = []
	var space_state: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	if space_state != null and _query_circle != null:
		var params: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
		params.shape = _query_circle
		params.transform = Transform2D(0.0, global_position)
		params.collision_mask = damage_area.collision_mask
		params.collide_with_areas = true
		params.collide_with_bodies = true
		for entry: Dictionary in space_state.intersect_shape(params, 32):
			var collider: Node = entry.get("collider", null) as Node
			if is_instance_valid(collider) and not targets.has(collider): targets.append(collider)
	detonation_hit.emit(global_position, blast_radius, targets)

func _bind_visual_sync() -> void:
	if is_instance_valid(_visual) and not _visual_is_local:
		visual_sync.remote_path = visual_sync.get_path_to(_visual)
		visual_sync.force_update_cache()
	else:
		visual_sync.remote_path = NodePath("")

func _force_cleanup_state() -> void:
	_active = false
	_phase = Phase.IDLE
	_elapsed = 0.0
	_silence_entered = false
	_impact_entered = false
	_detonated = false
	_disable_lights_immediate()
	if is_instance_valid(visual_sync): visual_sync.remote_path = NodePath("")
	if is_instance_valid(screen_fx): screen_fx.reset_immediate()
	if is_instance_valid(_visual):
		if _visual_is_local or not _visual.get_meta(&"_pool_managed", false):
			_visual.deactivate_to_pool()
		else:
			VFXPool.recycle(_visual)
	_visual = null
	if _needs_env_reset:
		_needs_env_reset = false
		reset_environment_requested.emit()

func _disable_lights_immediate() -> void:
	if is_instance_valid(singularity_light):
		singularity_light.enabled = false
		singularity_light.energy = 0.0
	if is_instance_valid(blast_light):
		blast_light.enabled = false
		blast_light.energy = 0.0

func _set_phase(new_phase: Phase) -> void:
	_phase = new_phase
	phase_changed.emit(int(new_phase))
