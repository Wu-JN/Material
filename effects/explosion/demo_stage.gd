extends Node2D

## 爆裂魔法（Explosion）独立预览与交互测试舞台
## [Space/左键] 释放  |  [Tab] 跨元素换肤  |  [R] 打断并全量复位  |  [S] 切换确定性种子

const EXPLOSION_LOGIC_SCENE: PackedScene = preload("./explosion.tscn")
const EXPLOSION_VISUAL_SCENE: PackedScene = preload("./explosion_visual.tscn")
const PALETTE_FIRE: VfxPalette = preload("res://common/palettes/palette_fire.tres")
const PALETTE_WATER: VfxPalette = preload("res://common/palettes/palette_water.tres")

const PHASE_NAMES: Array[String] = ["IDLE", "CHANTING", "COLLAPSE", "DETONATION", "DISSOLVE"]
const DEFAULT_TARGET: Vector2 = Vector2(285.0, 204.0)
const INITIAL_SEED: int = 2026

@export var ground_min_y: float = 194.0
@export var ground_max_y: float = 258.0

@onready var main_camera: Camera2D = $MainCamera
@onready var world_modulate: CanvasModulate = $WorldModulate
@onready var stage_director: VFXStageDirector = $StageDirector
@onready var pixel_vfx_layer: PixelVFXLayer = $PixelVFXLayer
@onready var target_reticle: Node2D = $TargetReticle
@onready var reticle_h: ColorRect = $TargetReticle/HBar
@onready var reticle_v: ColorRect = $TargetReticle/VBar
@onready var knight_caster: StageKnightCaster = $KnightCaster
@onready var enemies_root: Node2D = $Enemies
@onready var world_root: Node2D = $WorldRoot
@onready var status_label: Label = $DebugHUD/Margin/StatusLabel

var _palette_entries: Array[Dictionary] = []
var _palette_index: int = 0
var _current_seed: int = INITIAL_SEED
var _active_explosion: ExplosionLogic = null
var _current_phase_name: String = "IDLE"
var _last_hit_count: int = 0
var _cast_count: int = 0
var _dummies: Array[StageTargetDummy] = []


func _ready() -> void:
	# 仅在本舞台开启离屏 SubViewport 的 HDR 2D，突出魔法阵与核心光柱辉光（不影响 common 默认行为）
	if is_instance_valid(pixel_vfx_layer) and is_instance_valid(pixel_vfx_layer.sub_viewport):
		pixel_vfx_layer.sub_viewport.use_hdr_2d = true

	_palette_entries = [
		{"name": "Fire", "palette": PALETTE_FIRE, "skin": &"char"},
		{"name": "Water", "palette": PALETTE_WATER, "skin": &"ice"},
		{
			"name": "Arcane",
			"palette": VFXPalettes.to_vfx_palette("arcane", 1.5, 2.0, true, -32.0, true, 0.44),
			"skin": &"shadow",
		},
	]

	if is_instance_valid(stage_director):
		stage_director.deterministic_shake_seed = _current_seed

	VFXPool.register_world_root(world_root)
	# 常驻 1 实例复用
	VFXPool.prewarm(EXPLOSION_LOGIC_SCENE, 1, false)
	VFXPool.prewarm(EXPLOSION_VISUAL_SCENE, 1, true)

	target_reticle.global_position = DEFAULT_TARGET
	for child: Node in enemies_root.get_children():
		if child is StageTargetDummy:
			_dummies.append(child as StageTargetDummy)

	_apply_reticle_color()
	_update_hud()


func _exit_tree() -> void:
	if is_instance_valid(stage_director):
		stage_director.reset_all()


func _process(_delta: float) -> void:
	_update_hud()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if not ke.pressed or ke.echo:
			return
		match ke.keycode:
			KEY_SPACE:
				cast_explosion(DEFAULT_TARGET)
			KEY_TAB:
				cycle_palette()
				get_viewport().set_input_as_handled()
			KEY_R:
				interrupt_and_reset()
			KEY_S:
				cycle_seed()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			cast_explosion(get_global_mouse_position())
	elif event is InputEventMouseMotion and not is_instance_valid(_active_explosion):
		target_reticle.global_position = project_to_ground(get_global_mouse_position())


## 将任意目标坐标沿铅垂线投影到地面（点击空中时向下射线检测 Layer 1 地面，未命中则落至 ground_min_y）
func project_to_ground(world_pos: Vector2) -> Vector2:
	var projected_y: float = world_pos.y
	if world_pos.y < ground_min_y:
		projected_y = ground_min_y
		var space_state: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
		if space_state != null:
			var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
				world_pos,
				Vector2(world_pos.x, ground_max_y),
				1
			)
			var hit: Dictionary = space_state.intersect_ray(query)
			if not hit.is_empty():
				var hit_pos: Vector2 = hit["position"] as Vector2
				projected_y = hit_pos.y
	projected_y = clampf(projected_y, ground_min_y, ground_max_y)
	return Vector2(world_pos.x, projected_y).round()


## 在目标世界坐标对应的地面垂线落点释放完整爆裂魔法（重放前先安全回收旧实例以保持严格 1 实例复用）
func cast_explosion(target_pos: Vector2) -> ExplosionLogic:
	_recycle_active_explosion()
	if is_instance_valid(stage_director):
		stage_director.deterministic_shake_seed = _current_seed
		stage_director.reset_all()

	var grounded_pos: Vector2 = project_to_ground(target_pos)
	target_reticle.global_position = grounded_pos
	var entry: Dictionary = _get_current_palette_entry()
	var cur_pal: VfxPalette = entry["palette"] as VfxPalette
	var node: Node = VFXPool.spawn_paired(
		EXPLOSION_LOGIC_SCENE,
		EXPLOSION_VISUAL_SCENE,
		grounded_pos,
		Vector2.RIGHT,
		{
			"palette": cur_pal,
			"seed": _current_seed,
		}
	)
	var explosion: ExplosionLogic = node as ExplosionLogic
	if not is_instance_valid(explosion):
		return null

	_active_explosion = explosion
	_cast_count += 1
	_last_hit_count = 0

	var is_first_bind: bool = not explosion.phase_changed.is_connected(_on_explosion_phase_changed)
	stage_director.bind_vfx_signals(explosion)
	if is_first_bind:
		explosion.phase_changed.connect(_on_explosion_phase_changed)
		explosion.sync_initial_stage_requests()
	if not explosion.detonation_hit.is_connected(_on_explosion_detonation_hit):
		explosion.detonation_hit.connect(_on_explosion_detonation_hit)
	if not explosion.pool_finished.is_connected(_on_explosion_pool_finished):
		explosion.pool_finished.connect(_on_explosion_pool_finished)

	if is_instance_valid(knight_caster):
		knight_caster.play_preset(&"cast_staff", 0.35, 0.55)

	_update_hud()
	return explosion


## 循环切换预设调色板；若当前正在播放则实时换肤验证
func cycle_palette() -> void:
	if _palette_entries.is_empty():
		return
	_palette_index = (_palette_index + 1) % _palette_entries.size()
	_apply_current_palette()


## 按名称选择调色板（"Fire" / "Water" / "Arcane"，大小写不敏感）
func select_palette_by_name(pal_name: String) -> void:
	var target_lower: String = pal_name.to_lower()
	for i: int in range(_palette_entries.size()):
		var entry_name: String = String(_palette_entries[i]["name"]).to_lower()
		if entry_name == target_lower:
			_palette_index = i
			_apply_current_palette()
			return


## 递增确定性随机种子（同步舞台震屏种子）
func cycle_seed() -> void:
	_current_seed += 1
	if is_instance_valid(stage_director):
		stage_director.deterministic_shake_seed = _current_seed
	_update_hud()


## 强制打断并 100% 干净复位演出、相机、压暗、顿帧、施法者、靶标与对象池
func interrupt_and_reset() -> void:
	_recycle_active_explosion()
	if is_instance_valid(knight_caster):
		knight_caster.reset_to_idle()
	for dummy: StageTargetDummy in _dummies:
		if is_instance_valid(dummy):
			dummy.reset_dummy()
	_last_hit_count = 0
	_update_hud()


## 无参截帧入口：默认配色释放
func trigger_demo_cast() -> void:
	cast_explosion(DEFAULT_TARGET)


## 无参截帧入口：水系配色释放
func trigger_demo_cast_water() -> void:
	select_palette_by_name("Water")
	cast_explosion(DEFAULT_TARGET)


func get_active_explosion() -> ExplosionLogic:
	return _active_explosion


func get_current_palette_name() -> String:
	var entry: Dictionary = _get_current_palette_entry()
	return String(entry["name"]) if entry.has("name") else "Fire"


func get_current_seed() -> int:
	return _current_seed


func _apply_current_palette() -> void:
	var entry: Dictionary = _get_current_palette_entry()
	var cur_pal: VfxPalette = entry["palette"] as VfxPalette
	if is_instance_valid(_active_explosion):
		_active_explosion.apply_palette(cur_pal)
	_apply_reticle_color()
	_update_hud()


func _apply_reticle_color() -> void:
	var entry: Dictionary = _get_current_palette_entry()
	var pal: VfxPalette = entry["palette"] as VfxPalette
	var c: Color = pal.light_color if pal != null else Color.WHITE
	var tinted: Color = Color(c.r, c.g, c.b, 0.72)
	if is_instance_valid(reticle_h):
		reticle_h.color = tinted
	if is_instance_valid(reticle_v):
		reticle_v.color = tinted


func _get_current_palette_entry() -> Dictionary:
	if _palette_entries.is_empty():
		return {"name": "Fire", "palette": PALETTE_FIRE, "skin": &"char"}
	return _palette_entries[clampi(_palette_index, 0, _palette_entries.size() - 1)]


func _recycle_active_explosion() -> void:
	if is_instance_valid(_active_explosion):
		var old_exp: ExplosionLogic = _active_explosion
		_active_explosion = null
		VFXPool.recycle(old_exp)
	if is_instance_valid(stage_director):
		stage_director.reset_all()
	_current_phase_name = "IDLE"
	_update_hud()


func _on_explosion_phase_changed(phase: int) -> void:
	if phase >= 0 and phase < PHASE_NAMES.size():
		_current_phase_name = PHASE_NAMES[phase]
	_update_hud()


func _on_explosion_detonation_hit(center: Vector2, _radius: float, hit_targets: Array[Node]) -> void:
	_last_hit_count = hit_targets.size()
	var entry: Dictionary = _get_current_palette_entry()
	var cur_skin: StringName = entry["skin"] as StringName
	var cue: VFXHitCue = null
	if is_instance_valid(_active_explosion):
		cue = _active_explosion.get_detonation_cue()
	if cue == null:
		cue = VFXTiming.create_cue(0.0, 0.09, 11.0, 0.85, &"detonate", 3.2, cur_skin)

	for target: Node in hit_targets:
		if target is StageTargetDummy:
			var dummy: StageTargetDummy = target as StageTargetDummy
			dummy.facing_left = dummy.global_position.x < center.x
			dummy.apply_hit_cue(cue, cur_skin)
	_update_hud()


func _on_explosion_pool_finished(node: Node) -> void:
	if node == _active_explosion:
		_active_explosion = null
	_current_phase_name = "IDLE"
	_update_hud()


func _update_hud() -> void:
	if not is_instance_valid(status_label):
		return
	var logic_pool: int = VFXPool.get_pool_count(EXPLOSION_LOGIC_SCENE)
	var visual_pool: int = VFXPool.get_pool_count(EXPLOSION_VISUAL_SCENE)
	status_label.text = "[Space/Click] Cast | [Tab] Palette | [R] Reset | [S] Seed\nPhase: %s | Pal: %s | Seed: %d | Casts: %d | Hits: %d | Pool(L/V): %d/%d" % [
		_current_phase_name,
		get_current_palette_name(),
		_current_seed,
		_cast_count,
		_last_hit_count,
		logic_pool,
		visual_pool,
	]
