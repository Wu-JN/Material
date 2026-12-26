extends Node2D

const FIREBALL_SCENE := preload("./great_fireball.tscn")
const FIREBALL_VISUAL_SCENE := preload("./great_fireball_visual.tscn")
const FORGING_SPARK_SCENE := preload("./forging_spark.tscn")
const FORGING_SPARK_VISUAL_SCENE := preload("./forging_spark_visual.tscn")
const DEFAULT_FIRE_PALETTE := preload("res://common/palettes/palette_fire.tres")
const DEFAULT_WATER_PALETTE := preload("res://common/palettes/palette_water.tres")

## 可扩展元素调色板列表（后续新增雷球/光球等 .tres 只需追加到此数组即可按 Tab 轮切）
@export var test_palettes: Array[VfxPalette] = [DEFAULT_FIRE_PALETTE, DEFAULT_WATER_PALETTE]
@export var deterministic_seed: int = 1001

@onready var stage_director: VFXStageDirector = $VFXStageDirector
@onready var camera: Camera2D = $Camera2D
@onready var vfx_layer: PixelVFXLayer = $PixelVFXLayer
@onready var caster: StageKnightCaster = $StageKnightCaster
@onready var target_dummy: StageTargetDummy = $StageTargetDummy
@onready var dummy_collision: CollisionShape2D = $StageTargetDummy/CollisionShape2D
@onready var status_label: Label = $UI/StatusLabel
@onready var palette_label: Label = $UI/PaletteLabel

var _palette_index: int = 0
var _dummy_enabled: bool = true
var _auto_cast_enabled: bool = true
var _cast_count: int = 0
var _exploded_callbacks: Dictionary = {}


func _ready() -> void:
	if is_instance_valid(vfx_layer) and is_instance_valid(vfx_layer.sub_viewport):
		vfx_layer.sub_viewport.use_hdr_2d = true

	if test_palettes.is_empty():
		test_palettes = [DEFAULT_FIRE_PALETTE, DEFAULT_WATER_PALETTE]

	set_dummy_enabled(_dummy_enabled)
	_update_palette_label()

	VFXPool.register_world_root(self)
	VFXPool.prewarm(FIREBALL_SCENE, 4, false)
	VFXPool.prewarm(FIREBALL_VISUAL_SCENE, 4, true)
	VFXPool.prewarm(FORGING_SPARK_SCENE, 16, false)
	VFXPool.prewarm(FORGING_SPARK_VISUAL_SCENE, 16, true)

	if _auto_cast_enabled:
		var timer: SceneTreeTimer = get_tree().create_timer(0.35)
		timer.timeout.connect(func() -> void:
			if is_inside_tree() and _auto_cast_enabled:
				cast_fireball(Vector2.RIGHT)
		)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.pressed and not key_ev.echo:
			if key_ev.keycode == KEY_TAB:
				toggle_palette()
				get_viewport().set_input_as_handled()
			elif key_ev.keycode == KEY_SPACE or key_ev.is_action_pressed("ui_accept"):
				cast_fireball(Vector2.RIGHT)
			elif key_ev.keycode == KEY_W:
				set_dummy_enabled(not _dummy_enabled)
	elif event is InputEventMouseButton:
		var btn_ev: InputEventMouseButton = event as InputEventMouseButton
		if btn_ev.pressed and btn_ev.button_index == MOUSE_BUTTON_LEFT:
			var aim: Vector2 = get_global_mouse_position() - caster.get_cast_origin_world()
			cast_fireball(aim if aim.length_squared() > 1.0 else Vector2.RIGHT)


## 切换下一发待发射的调色板（不修改空中已飞出的旧弹体，便于同屏对比与验收零串色）
func toggle_palette() -> void:
	if test_palettes.is_empty():
		return
	set_palette_index((_palette_index + 1) % test_palettes.size())


func set_palette_index(idx: int) -> void:
	if test_palettes.is_empty():
		return
	_palette_index = clampi(idx, 0, test_palettes.size() - 1)
	_update_palette_label()


func get_active_palette() -> VfxPalette:
	if test_palettes.is_empty():
		return DEFAULT_FIRE_PALETTE
	return test_palettes[clampi(_palette_index, 0, test_palettes.size() - 1)]


func set_dummy_enabled(enabled: bool) -> void:
	_dummy_enabled = enabled
	target_dummy.visible = enabled
	target_dummy.set_deferred(&"monitoring", enabled)
	target_dummy.set_deferred(&"monitorable", enabled)
	if is_instance_valid(dummy_collision):
		dummy_collision.set_deferred(&"disabled", not enabled)
	if not enabled:
		target_dummy.reset_dummy()
	_update_status_label()


func cast_fireball(
	dir: Vector2 = Vector2.RIGHT,
	palette_override: VfxPalette = null,
	seed_override: int = -1
) -> GreatFireball:
	var norm_dir: Vector2 = dir.normalized() if dir.length_squared() > 0.0 else Vector2.RIGHT
	var active_pal: VfxPalette = palette_override if palette_override != null else get_active_palette()
	var cast_seed: int = seed_override if seed_override > 0 else deterministic_seed + _cast_count
	_cast_count += 1

	caster.facing_left = (norm_dir.x < -0.05)
	if active_pal != null:
		var lc: Color = active_pal.light_color
		caster.ghost_color = Color(lc.r, lc.g, lc.b, 0.55)
	caster.play_pose_track(KnightRigSolver.build_preset_track(&"cast_fire", 0.20, 0.45), 0.0)
	var origin: Vector2 = caster.get_cast_origin_world()

	var fb: GreatFireball = VFXPool.spawn_paired(
		FIREBALL_SCENE,
		FIREBALL_VISUAL_SCENE,
		origin,
		norm_dir,
		{
			"caster": caster,
			"vfx_layer": vfx_layer,
			"palette": active_pal,
			"seed": cast_seed,
		}
	) as GreatFireball
	if is_instance_valid(fb):
		if is_instance_valid(stage_director):
			stage_director.bind_vfx_signals(fb)
		var fb_id: int = fb.get_instance_id()
		if not _exploded_callbacks.has(fb_id):
			_exploded_callbacks[fb_id] = _on_fireball_exploded.bind(fb)
		var cb: Callable = _exploded_callbacks[fb_id] as Callable
		if not fb.exploded.is_connected(cb):
			fb.exploded.connect(cb)
	return fb


## 供联系表截帧脚本触发（render_sheet.ps1 -TriggerMethod）
func demo_cast_water() -> void:
	_auto_cast_enabled = false
	if test_palettes.size() > 1:
		set_palette_index(1)
	cast_fireball(Vector2.RIGHT, get_active_palette(), deterministic_seed)


## 供联系表截帧脚本触发（render_sheet.ps1 -TriggerMethod）
func demo_cast_open() -> void:
	_auto_cast_enabled = false
	set_dummy_enabled(false)
	cast_fireball(Vector2.RIGHT, get_active_palette(), deterministic_seed)


func _on_fireball_exploded(_hit_pos: Vector2, hit_target: Node, fb: GreatFireball) -> void:
	if hit_target == target_dummy and is_instance_valid(target_dummy) and is_instance_valid(fb):
		var impact_cue: VFXHitCue = null
		for cue in fb.get_timing().get_sorted_hits():
			if cue.tag == &"impact":
				impact_cue = cue
				break
		var pal: VfxPalette = fb.get_active_palette()
		var skin: StringName = _infer_dummy_skin(pal)
		if impact_cue != null:
			target_dummy.apply_hit_cue(impact_cue, skin)
		else:
			target_dummy.hit({"push": 1.6, "skin": skin})


func _infer_dummy_skin(pal: VfxPalette) -> StringName:
	if pal == null:
		return &"char"
	var p_name: String = pal.resource_path.get_file().get_basename().to_lower()
	if p_name.contains("water") or p_name.contains("ice") or p_name.contains("frost"):
		return &"ice"
	if p_name.contains("thunder") or p_name.contains("volt") or p_name.contains("electric") or p_name.contains("lightning"):
		return &"shock"
	if p_name.contains("holy") or p_name.contains("light") or p_name.contains("gold"):
		return &"holy"
	if p_name.contains("poison") or p_name.contains("toxic") or p_name.contains("acid"):
		return &"poison"
	if p_name.contains("shadow") or p_name.contains("dark") or p_name.contains("void"):
		return &"shadow"
	return &"char"


func _format_palette_label(pal: VfxPalette) -> String:
	if pal == null:
		return "Palette: Default"
	var file_name: String = pal.resource_path.get_file()
	if file_name.is_empty():
		return "Palette: Custom"
	var short_name: String = file_name.get_basename().trim_prefix("palette_").capitalize()
	return "Palette: %s (%s)" % [short_name, file_name]


func _update_palette_label() -> void:
	if not is_instance_valid(palette_label):
		return
	var pal: VfxPalette = get_active_palette()
	palette_label.text = _format_palette_label(pal)
	if pal != null:
		var lc: Color = pal.light_color
		palette_label.add_theme_color_override(&"font_color", Color(lc.r, lc.g, lc.b, 1.0))


func _update_status_label() -> void:
	if not is_instance_valid(status_label):
		return
	var dummy_text: String = "ON" if _dummy_enabled else "OFF"
	status_label.text = "[Space/Click] Cast | [Tab] Palette | [W] Dummy: %s" % dummy_text
