class_name SpiritChainsLogic
extends Node2D

## 天罗锁链主世界逻辑控制器：4 阶段纯浮点状态机、打击锚点、光源、碰撞与全屏后处理。

signal pool_finished(node: Node)
signal atmosphere_darken_requested(target_color: Color, duration: float)
signal camera_zoom_requested(zoom_scale: float, duration: float)
signal camera_shake_requested(intensity: float, duration: float)
signal hitstop_requested(duration: float, time_scale: float)
signal hit_cue_requested(cue: VFXHitCue)
signal reset_environment_requested()
signal chains_hit(center: Vector2, hit_targets: Array[Node], cue: VFXHitCue)

const DEFAULT_PALETTE: VfxPalette = preload("./spirit_chains_palette.tres")
const TIMING: VFXTiming = preload("./spirit_chains_timing.tres")
const TOTAL_DURATION: float = 3.15

@onready var damage_area: Area2D = $DamageArea
@onready var ground_light: PointLight2D = $GroundLight
@onready var core_light: PointLight2D = $CoreLight
@onready var screen_vfx_layer: ScreenVFXLayer = $ScreenVFXLayer

var _visual: SpiritChainsVisual = null
var _active_palette: VfxPalette = DEFAULT_PALETTE
var _caster: Node = null
var _active: bool = false
var _elapsed: float = 0.0
var _anim_time: float = 0.0
var _speed_scale: float = 1.0
var _light_scale: float = 1.0
var _stage: int = 0
var _initial_synced: bool = false
var _recovery_released: bool = false
var _ground_spike: float = 0.0
var _core_spike: float = 0.0
var _impact_frames_left: int = 0


func _ready() -> void:
	damage_area.set_deferred("monitoring", false)
	_set_lights_active(false)
	if is_instance_valid(screen_vfx_layer): screen_vfx_layer.reset_immediate()
	apply_palette(DEFAULT_PALETTE)
	if not get_meta(&"_pool_managed", false):
		visible = false; process_mode = Node.PROCESS_MODE_DISABLED

func _exit_tree() -> void:
	if is_instance_valid(screen_vfx_layer): screen_vfx_layer.reset_immediate()


func _process(delta: float) -> void:
	if not _active:
		return
	_advance_impact_frame()
	if not _initial_synced:
		sync_initial_stage_requests()
	var dt: float = delta * _speed_scale
	var prev_t: float = _elapsed
	_elapsed += dt
	_anim_time += dt
	_update_stage_transitions()
	_dispatch_cues(prev_t, _elapsed)
	if _elapsed >= 2.20 and not _recovery_released:
		_recovery_released = true
		camera_zoom_requested.emit(1.0, 0.55)
		atmosphere_darken_requested.emit(Color.WHITE, 0.65)
	var overload_u: float = clampf((_elapsed - 1.35) / 0.75, 0.0, 1.0)
	var shatter_u: float = clampf((_elapsed - 2.10) / 0.55, 0.0, 1.0)
	var decay: float = exp(-7.5 * dt)
	_ground_spike *= decay
	_core_spike *= decay
	var base_e: float = _active_palette.light_energy * _light_scale
	var fade_out: float = 1.0 - clampf((_elapsed - 2.35) / 0.85, 0.0, 1.0)
	ground_light.energy = maxf(0.0, base_e * (0.25 * fade_out + _ground_spike * 0.75) * (1.0 - shatter_u * 0.4))
	core_light.energy = maxf(0.0, base_e * (0.85 * overload_u * fade_out + _core_spike * 0.95))
	if is_instance_valid(_visual):
		_visual.sync_stage_state(_elapsed, _anim_time, _stage, overload_u, shatter_u)
	if _elapsed >= TOTAL_DURATION: _finish_and_recycle()

func activate_from_pool(data: Dictionary) -> void:
	global_position = data.get("position", Vector2.ZERO) as Vector2
	rotation = 0.0; scale = Vector2.ONE
	_caster = data.get("caster", null) as Node
	_speed_scale = maxf(0.0, float(data.get("speed_scale", 1.0)))
	_light_scale = maxf(0.0, float(data.get("light_scale", 1.0)))
	var raw_pal: Variant = data.get("palette", null)
	apply_palette(raw_pal as VfxPalette if raw_pal is VfxPalette else DEFAULT_PALETTE)
	_active = true
	_elapsed = 0.0
	_anim_time = 0.0
	_stage = 1
	_initial_synced = false
	_recovery_released = false
	_ground_spike = 0.0
	_core_spike = 0.0
	_impact_frames_left = 0
	damage_area.set_deferred("monitoring", true)
	_set_lights_active(true)
	if is_instance_valid(screen_vfx_layer):
		screen_vfx_layer.reset_immediate()
	_visual = data.get("visual", null) as SpiritChainsVisual
	if is_instance_valid(_visual):
		var v_data: Dictionary = data.duplicate()
		v_data["position"] = global_position
		v_data["palette"] = _active_palette
		v_data["light_scale"] = _light_scale
		_visual.activate_from_pool(v_data)
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT


func deactivate_to_pool() -> void:
	_active = false
	_elapsed = 0.0
	_anim_time = 0.0
	_stage = 0
	_impact_frames_left = 0
	_ground_spike = 0.0
	_core_spike = 0.0
	_caster = null
	damage_area.set_deferred("monitoring", false)
	_set_lights_active(false)
	if is_instance_valid(screen_vfx_layer):
		screen_vfx_layer.reset_immediate()
	if is_instance_valid(_visual):
		var v: SpiritChainsVisual = _visual
		_visual = null
		VFXPool.recycle(v)


func interrupt_and_recycle() -> void:
	_impact_frames_left = 0
	if is_instance_valid(screen_vfx_layer):
		screen_vfx_layer.reset_immediate()
	_finish_and_recycle()


func sync_initial_stage_requests() -> void:
	if _initial_synced:
		return
	_initial_synced = true
	var tint: Color = Color(0.62, 0.60, 0.68).lerp(_active_palette.light_color, 0.22)
	atmosphere_darken_requested.emit(Color(tint.r, tint.g, tint.b, 1.0), 0.35)
	camera_zoom_requested.emit(1.03, 0.40)


func apply_palette(palette: VfxPalette) -> void:
	_active_palette = palette if palette != null else DEFAULT_PALETTE
	ground_light.color = _active_palette.light_color
	core_light.color = _active_palette.light_color
	if is_instance_valid(_visual):
		_visual.apply_palette(_active_palette)


func get_active_palette() -> VfxPalette: return _active_palette
func get_timing() -> VFXTiming: return TIMING
func get_visual() -> SpiritChainsVisual: return _visual


func _set_lights_active(on: bool) -> void:
	ground_light.enabled = on
	core_light.enabled = on
	ground_light.energy = 0.0
	core_light.energy = 0.0


func _update_stage_transitions() -> void:
	if _stage < 2 and _elapsed >= 0.45:
		_stage = 2
	if _stage < 3 and _elapsed >= 1.35:
		_stage = 3
		camera_zoom_requested.emit(1.07, 0.65)
		var deep: Color = Color(0.50, 0.48, 0.56).lerp(_active_palette.light_color * 0.55, 0.22)
		atmosphere_darken_requested.emit(Color(deep.r, deep.g, deep.b, 1.0), 0.55)
	if _stage < 4 and _elapsed >= 2.10:
		_stage = 4


func _dispatch_cues(prev_t: float, curr_t: float) -> void:
	var core_pos: Vector2 = global_position + Vector2(0.0, -24.0)
	for cue in TIMING.get_hits_in_window(-0.001 if prev_t <= 0.0 else prev_t, curr_t):
		hit_cue_requested.emit(cue)
		if cue.tag != &"cast":
			chains_hit.emit(core_pos, _collect_hit_targets(), cue)
		if cue.tag == &"bind_ground":
			_ground_spike = maxf(_ground_spike, 1.15)
			_core_spike = maxf(_core_spike, 0.55)
		elif cue.tag == &"pierce_sky" or cue.tag == &"lock_complete":
			_ground_spike = maxf(_ground_spike, 1.45)
			_core_spike = maxf(_core_spike, 0.95)
		elif cue.tag == &"overload":
			_core_spike = maxf(_core_spike, 1.0)
		elif cue.tag == &"shatter":
			_trigger_shatter(core_pos)


func _trigger_shatter(core_pos: Vector2) -> void:
	_ground_spike = 2.0
	_core_spike = 2.6
	if is_instance_valid(_visual):
		_visual.trigger_shatter_burst()
	if is_instance_valid(screen_vfx_layer):
		_impact_frames_left = 2
		screen_vfx_layer.set_impact_frame(true, core_pos, false, 0.34, 0.48)
		screen_vfx_layer.trigger_white_flash(0.35, 0.12, _active_palette.light_color.lightened(0.65))
		screen_vfx_layer.trigger_shockwave(core_pos, 0.42, 0.95, 0.032)


func _advance_impact_frame() -> void:
	if _impact_frames_left <= 0 or not is_instance_valid(screen_vfx_layer):
		return
	_impact_frames_left -= 1
	if _impact_frames_left == 1:
		screen_vfx_layer.set_impact_frame(true, global_position + Vector2(0.0, -24.0), true, 0.34, 0.48)
	elif _impact_frames_left == 0:
		screen_vfx_layer.set_impact_frame(false)


func _collect_hit_targets() -> Array[Node]:
	var targets: Array[Node] = []
	for area in damage_area.get_overlapping_areas():
		if is_instance_valid(area) and area != _caster and not targets.has(area):
			targets.append(area)
	for body in damage_area.get_overlapping_bodies():
		if is_instance_valid(body) and body != _caster and not targets.has(body):
			targets.append(body)
	return targets


func _finish_and_recycle() -> void:
	reset_environment_requested.emit()
	if pool_finished.get_connections().is_empty():
		deactivate_to_pool()
	else:
		pool_finished.emit(self)
