class_name ExplosionLogic
extends Node2D

## 爆裂魔法（Explosion）主世界逻辑控制器
## 由 VFXTiming 驱动四阶段演出、VFXSeed 锁定确定性种子、VfxPalette 驱动光照与氛围配色。
signal pool_finished(node: Node)
signal phase_changed(phase: int)
signal atmosphere_darken_requested(target_color: Color, duration: float)
signal camera_zoom_requested(zoom_scale: float, duration: float)
signal hit_cue_requested(cue: VFXHitCue)
signal detonation_hit(center: Vector2, radius: float, hit_targets: Array[Node])
signal reset_environment_requested()

enum Phase { IDLE, CHANTING, COLLAPSE, DETONATION, DISSOLVE }

const VISUAL_SCENE: PackedScene = preload("./explosion_visual.tscn")
const DEFAULT_TIMING_RES: VFXTiming = preload("./explosion_timing.tres")
const DEFAULT_PALETTE_RES: VfxPalette = preload("res://common/palettes/palette_fire.tres")
const TAG_CHANT := &"chant"
const TAG_COLLAPSE := &"collapse"
const TAG_SILENCE := &"silence"
const TAG_IMPACT := &"impact"
const TAG_DETONATE := &"detonate"
const TAG_DISSOLVE := &"dissolve"

@export var timing: VFXTiming = DEFAULT_TIMING_RES
@export var default_palette: VfxPalette = DEFAULT_PALETTE_RES
@export var default_seed: int = 1
@export var blast_radius: float = 96.0
@export var zoom_out_scale: float = 0.78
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

var _active_timing: VFXTiming = null
var _t_collapse: float = 1.80
var _t_silence: float = 2.20
var _t_impact: float = 2.35
var _t_detonate: float = 2.40
var _t_dissolve: float = 3.80
var _t_end: float = 5.50
var _detonation_cue: VFXHitCue = null

var _active_palette: VfxPalette = null
var _active_seed: int = 1
var _light_scale: float = 1.0
var _light_energy_mult: float = 1.6
var _speed_scale: float = 1.0
var _flip_x: bool = false
var _resolved_darken_color: Color = Color(0.24, 0.10, 0.22, 1.0)
var _resolved_flash_color: Color = Color(1.0, 0.98, 0.92, 1.0)

func _ready() -> void:
	_query_circle = (damage_shape.shape.duplicate() as CircleShape2D) if (damage_shape.shape is CircleShape2D) else CircleShape2D.new()
	_query_circle.radius = blast_radius
	damage_shape.shape = _query_circle
	_cache_timing_boundaries()
	apply_palette(default_palette)
	_disable_lights_immediate()
	if is_instance_valid(singularity_light): singularity_light.scale = VfxSpace.ground_scale(1.15)
	if is_instance_valid(blast_light): blast_light.scale = VfxSpace.ground_scale(1.38)
	if is_instance_valid(screen_fx):
		screen_fx.layer = VfxSpace.SCREEN_VFX_CANVAS_LAYER
		screen_fx.reset_immediate()
	if auto_launch and not get_meta(&"_pool_managed", false): call_deferred(&"_launch_standalone")

func _exit_tree() -> void:
	_force_cleanup_state()

func _process(delta: float) -> void:
	if not _active: return
	var prev_elapsed: float = _elapsed
	_elapsed += delta * _speed_scale
	for cue: VFXHitCue in _active_timing.get_hits_in_window(prev_elapsed, _elapsed):
		_dispatch_cue(cue)

	if _phase == Phase.CHANTING:
		singularity_light.energy = (0.16 + clampf(_elapsed / maxf(_t_collapse, 0.01), 0.0, 1.0) * 0.42) * _light_energy_mult
	elif _phase == Phase.COLLAPSE:
		if not _silence_entered:
			var cp: float = clampf((_elapsed - _t_collapse) / maxf(_t_silence - _t_collapse, 0.01), 0.0, 1.0)
			singularity_light.energy = (0.58 + cp * 0.67) * _light_energy_mult
			singularity_light.texture_scale = lerpf(1.5, 0.65, cp)
		elif _impact_entered:
			var ip: float = clampf((_elapsed - _t_impact) / maxf(_t_detonate - _t_impact, 0.01), 0.0, 1.0)
			var frame_step: int = 0 if ip < 0.50 else 1
			if frame_step != _impact_flip_state:
				_impact_flip_state = frame_step
				if is_instance_valid(screen_fx):
					screen_fx.set_impact_frame(true, global_position + Vector2(0.0, -8.0), frame_step == 1)
	elif _phase == Phase.DETONATION:
		var dp: float = clampf((_elapsed - _t_detonate) / maxf(_t_dissolve - _t_detonate, 0.01), 0.0, 1.0)
		blast_light.energy = lerpf(1.15, 0.45, dp) * _light_energy_mult
	elif _phase == Phase.DISSOLVE:
		var sp: float = clampf((_elapsed - _t_dissolve) / maxf(_t_end - _t_dissolve, 0.01), 0.0, 1.0)
		blast_light.energy = maxf(0.0, lerpf(0.45, 0.0, sp * 1.55)) * _light_energy_mult
		if blast_light.energy <= 0.01: blast_light.enabled = false
	if _elapsed >= _t_end: _finish_sequence()

## VFXPool 鸭子类型出池激活（支持 seed/take/palette/palette_preset/light_scale/speed_scale/flip/blast_radius）
func activate_from_pool(data: Dictionary) -> void:
	if data.has("position"): global_position = data["position"] as Vector2
	rotation = 0.0
	scale = Vector2.ONE
	if data.has("blast_radius"):
		blast_radius = float(data["blast_radius"])
		if _query_circle != null: _query_circle.radius = blast_radius
	_active_seed = VFXSeed.resolve_seed(data, default_seed)
	_light_scale = maxf(0.0, float(data["light_scale"])) if data.has("light_scale") else 1.0
	_speed_scale = maxf(0.0, float(data["speed_scale"])) if data.has("speed_scale") else 1.0
	_flip_x = bool(data["flip"]) if data.has("flip") else false
	_cache_timing_boundaries()
	var resolved_pal: VfxPalette = _resolve_palette_from_params(data)
	_visual = data.get("visual", null) as ExplosionVisual
	_visual_is_local = false
	apply_palette(resolved_pal)
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	_start_sequence()

## VFXPool 鸭子类型入池休眠（全量兜底复位）
func deactivate_to_pool() -> void:
	_force_cleanup_state()
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED

## 标准数据驱动换肤接口（传 null 安全回退 default_palette 防对象池复用串色）
func apply_palette(palette: VfxPalette) -> void:
	var effective: VfxPalette = palette if palette != null else (default_palette if default_palette != null else DEFAULT_PALETTE_RES)
	_active_palette = effective
	_light_energy_mult = maxf(0.0, effective.light_energy) * _light_scale
	if is_instance_valid(singularity_light): singularity_light.color = effective.light_color.lerp(Color.WHITE, 0.55)
	if is_instance_valid(blast_light): blast_light.color = effective.light_color
	_resolved_darken_color = _derive_darken_color(effective)
	_resolved_flash_color = _derive_flash_color(effective)
	if _active and (_phase == Phase.CHANTING or _phase == Phase.COLLAPSE):
		atmosphere_darken_requested.emit(_resolved_darken_color, 0.25)
	if is_instance_valid(_visual): _visual.apply_palette(effective)

## 首次出池在外部绑定信号后补同步一次初始舞台压暗/缩放请求与当前阶段名
func sync_initial_stage_requests() -> void:
	if not _active: return
	phase_changed.emit(int(_phase))
	if _phase == Phase.CHANTING:
		atmosphere_darken_requested.emit(_resolved_darken_color, minf(1.5, _t_collapse))
		camera_zoom_requested.emit(zoom_out_scale, minf(1.7, _t_collapse))

## 中途立即打断并归还对象池（或本地复位）
func interrupt() -> void:
	if not _active and _phase == Phase.IDLE: return
	if get_meta(&"_pool_managed", false): VFXPool.recycle(self)
	else: deactivate_to_pool()

func get_current_phase() -> Phase: return _phase
func get_timing() -> VFXTiming:
	if _active_timing == null: _cache_timing_boundaries()
	return _active_timing
func get_detonation_cue() -> VFXHitCue:
	if _detonation_cue == null: _cache_timing_boundaries()
	return _detonation_cue
func get_active_seed() -> int: return _active_seed
func get_darken_color() -> Color: return _resolved_darken_color
func get_flash_color() -> Color: return _resolved_flash_color

func _launch_standalone() -> void:
	var vis: ExplosionVisual = VISUAL_SCENE.instantiate() as ExplosionVisual
	add_child(vis)
	_visual = vis
	_visual_is_local = true
	_active_seed = VFXSeed.resolve_seed({}, default_seed)
	apply_palette(default_palette)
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
	if is_instance_valid(_visual):
		_visual.activate_from_pool({
			"position": global_position, "seed": _active_seed, "palette": _active_palette,
			"light_scale": _light_scale, "speed_scale": _speed_scale, "flip": _flip_x,
		})
	if is_instance_valid(screen_fx): screen_fx.reset_immediate()
	singularity_light.enabled = true
	singularity_light.energy = 0.16 * _light_energy_mult
	singularity_light.texture_scale = 1.5
	blast_light.enabled = false
	blast_light.energy = 0.0
	_set_phase(Phase.CHANTING)
	atmosphere_darken_requested.emit(_resolved_darken_color, minf(1.5, _t_collapse))
	camera_zoom_requested.emit(zoom_out_scale, minf(1.7, _t_collapse))
	if is_instance_valid(_visual): _visual.begin_chanting(_t_collapse)

func _dispatch_cue(cue: VFXHitCue) -> void:
	if cue == null: return
	match cue.tag:
		TAG_CHANT: pass
		TAG_COLLAPSE: _enter_collapse()
		TAG_SILENCE: _enter_silence()
		TAG_IMPACT: _enter_impact_frame()
		TAG_DETONATE: _enter_detonation(cue)
		TAG_DISSOLVE: _enter_dissolve()
		_:
			if cue.freeze_duration > 0.0 or cue.shake_intensity > 0.0:
				hit_cue_requested.emit(cue)

func _enter_collapse() -> void:
	if _phase != Phase.CHANTING: return
	_set_phase(Phase.COLLAPSE)
	if is_instance_valid(_visual): _visual.begin_collapse(maxf(_t_silence - _t_collapse, 0.05))

func _enter_silence() -> void:
	if _silence_entered: return
	_silence_entered = true
	singularity_light.energy = 1.25 * _light_energy_mult
	singularity_light.texture_scale = 0.52
	if is_instance_valid(_visual): _visual.begin_silence()

func _enter_impact_frame() -> void:
	if _impact_entered: return
	_impact_entered = true
	_impact_flip_state = 0
	if is_instance_valid(_visual): _visual.begin_impact_core()
	if is_instance_valid(screen_fx): screen_fx.set_impact_frame(true, global_position + Vector2(0.0, -8.0), false)

func _enter_detonation(cue: VFXHitCue) -> void:
	if _detonated: return
	_detonated = true
	_set_phase(Phase.DETONATION)
	singularity_light.enabled = false
	blast_light.enabled = true
	blast_light.energy = 1.15 * _light_energy_mult
	if is_instance_valid(screen_fx):
		screen_fx.set_impact_frame(false)
		screen_fx.trigger_white_flash(0.95, 0.20, _resolved_flash_color)
		screen_fx.trigger_shockwave(global_position + Vector2(0.0, -10.0), 0.55, 1.35, 0.045)
	if is_instance_valid(_visual): _visual.begin_detonation(maxf(_t_dissolve - _t_detonate, 0.1))
	_perform_detonation_damage_query()
	var effective_cue: VFXHitCue = cue if cue != null else _detonation_cue
	if effective_cue != null and (effective_cue.freeze_duration > 0.0 or effective_cue.shake_intensity > 0.0):
		hit_cue_requested.emit(effective_cue)

func _enter_dissolve() -> void:
	if _phase == Phase.DISSOLVE: return
	_set_phase(Phase.DISSOLVE)
	var dis_dur: float = maxf(_t_end - _t_dissolve, 0.2)
	if is_instance_valid(_visual): _visual.begin_dissolve(dis_dur)
	atmosphere_darken_requested.emit(Color.WHITE, minf(1.3, dis_dur * 0.8))
	camera_zoom_requested.emit(1.0, minf(1.4, dis_dur * 0.85))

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
	_impact_flip_state = 0
	_detonated = false
	_speed_scale = 1.0
	_light_scale = 1.0
	_disable_lights_immediate()
	if is_instance_valid(visual_sync): visual_sync.remote_path = NodePath("")
	if is_instance_valid(screen_fx): screen_fx.reset_immediate()
	if is_instance_valid(_visual):
		if _visual_is_local or not _visual.get_meta(&"_pool_managed", false): _visual.deactivate_to_pool()
		else: VFXPool.recycle(_visual)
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

func _cache_timing_boundaries() -> void:
	_active_timing = timing if timing != null else _build_fallback_timing()
	_t_detonate = maxf(0.2, _active_timing.windup)
	_t_dissolve = _t_detonate + maxf(0.1, _active_timing.duration)
	_t_end = _t_dissolve + maxf(0.1, _active_timing.recovery)
	_t_collapse = _t_detonate * 0.75
	_t_silence = _t_detonate * 0.916
	_t_impact = _t_detonate * 0.979
	_detonation_cue = null
	for cue: VFXHitCue in _active_timing.get_sorted_hits():
		match cue.tag:
			TAG_COLLAPSE: _t_collapse = cue.time
			TAG_SILENCE: _t_silence = cue.time
			TAG_IMPACT: _t_impact = cue.time
			TAG_DETONATE:
				_t_detonate = cue.time
				_detonation_cue = cue
			TAG_DISSOLVE: _t_dissolve = cue.time
	if _detonation_cue == null:
		_detonation_cue = VFXTiming.create_cue(_t_detonate, 0.09, 11.0, 0.85, TAG_DETONATE, 3.2, &"char")

func _build_fallback_timing() -> VFXTiming:
	var fb: VFXTiming = VFXTiming.new()
	fb.windup = 2.4; fb.duration = 1.4; fb.recovery = 1.7; fb.loop = false; fb.fps = 16
	fb.hits = [
		VFXTiming.create_cue(0.0, 0.0, 0.0, 0.0, TAG_CHANT, 0.0),
		VFXTiming.create_cue(1.8, 0.0, 0.0, 0.0, TAG_COLLAPSE, 0.0),
		VFXTiming.create_cue(2.2, 0.0, 0.0, 0.0, TAG_SILENCE, 0.0),
		VFXTiming.create_cue(2.35, 0.0, 0.0, 0.0, TAG_IMPACT, 0.0),
		VFXTiming.create_cue(2.4, 0.09, 11.0, 0.85, TAG_DETONATE, 3.2, &"char"),
		VFXTiming.create_cue(3.8, 0.0, 0.0, 0.0, TAG_DISSOLVE, 0.0),
	]
	return fb

func _resolve_palette_from_params(data: Dictionary) -> VfxPalette:
	if data.has("palette"):
		var raw: Variant = data["palette"]
		if raw is VfxPalette: return raw as VfxPalette
		if raw is PackedColorArray and not (raw as PackedColorArray).is_empty():
			return _build_palette_from_ramp(raw as PackedColorArray)
	if data.has("palette_preset"):
		return VFXPalettes.to_vfx_palette(String(data["palette_preset"]))
	return null

func _build_palette_from_ramp(ramp: PackedColorArray) -> VfxPalette:
	var pal: VfxPalette = VfxPalette.new()
	var tex: GradientTexture1D = GradientTexture1D.new()
	tex.width = 64
	tex.gradient = VFXPalettes.to_gradient(ramp, false)
	pal.color_ramp = tex
	pal.particle_gradient = VFXPalettes.to_gradient(ramp, true)
	pal.light_color = ramp[clampi(int(roundf(float(ramp.size() - 1) * 0.72)), 0, ramp.size() - 1)]
	pal.light_energy = default_palette.light_energy if default_palette != null else 1.4
	pal.glow_intensity = default_palette.glow_intensity if default_palette != null else 1.6
	return pal

func _derive_darken_color(pal: VfxPalette) -> Color:
	var base: Color = pal.light_color
	if pal.color_ramp != null and pal.color_ramp.gradient != null:
		base = pal.color_ramp.gradient.sample(0.05).lerp(pal.color_ramp.gradient.sample(0.25), 0.35)
	var lum: float = maxf(0.001, base.r * 0.299 + base.g * 0.587 + base.b * 0.114)
	var s: float = clampf(0.18 / lum, 0.25, 1.15)
	return Color(clampf(base.r * s, 0.08, 0.28), clampf(base.g * s, 0.08, 0.28), clampf(base.b * s, 0.12, 0.34), 1.0)

func _derive_flash_color(pal: VfxPalette) -> Color:
	var hot: Color = pal.color_ramp.gradient.sample(0.98) if (pal.color_ramp != null and pal.color_ramp.gradient != null) else pal.light_color
	var m: Color = hot.lerp(Color.WHITE, 0.72)
	return Color(m.r, m.g, m.b, 1.0)
