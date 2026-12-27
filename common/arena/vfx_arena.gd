extends Node2D

## 全项目唯一公用 2.5D VFX 试炼场（仅用于预览调试，正式导出时随 common/arena/ 一并剔除）
## 快捷键与可点击 HUD 工具栏完全等价：[1/2/3/4/5] 切技能 | [Space/左键] 释放 | [Tab] 切调色板 | [S] 切种子 | [R] 复位

enum SkillId { FIREBALL = 0, EXPLOSION = 1, TALISMAN = 2, FLYING_SWORDS = 3, SPIRIT_CHAINS = 4 }

const FIREBALL_LOGIC: PackedScene = preload("res://effects/great_fireball/great_fireball.tscn")
const FIREBALL_VISUAL: PackedScene = preload("res://effects/great_fireball/great_fireball_visual.tscn")
const SPARK_LOGIC: PackedScene = preload("res://effects/great_fireball/forging_spark.tscn")
const SPARK_VISUAL: PackedScene = preload("res://effects/great_fireball/forging_spark_visual.tscn")
const EXPLOSION_LOGIC: PackedScene = preload("res://effects/explosion/explosion.tscn")
const EXPLOSION_VISUAL: PackedScene = preload("res://effects/explosion/explosion_visual.tscn")
const TALISMAN_LOGIC: PackedScene = preload("res://effects/talisman_array/talisman_array.tscn")
const TALISMAN_VISUAL: PackedScene = preload("res://effects/talisman_array/talisman_array_visual.tscn")
const SWORDS_LOGIC: PackedScene = preload("res://effects/flying_swords/flying_swords.tscn")
const SWORDS_VISUAL: PackedScene = preload("res://effects/flying_swords/flying_swords_visual.tscn")
const CHAINS_LOGIC: PackedScene = preload("res://effects/spirit_chains/spirit_chains.tscn")
const CHAINS_VISUAL: PackedScene = preload("res://effects/spirit_chains/spirit_chains_visual.tscn")
const PALETTE_FIRE: VfxPalette = preload("res://common/palettes/palette_fire.tres")
const PALETTE_WATER: VfxPalette = preload("res://common/palettes/palette_water.tres")

const SKILL_NAMES: Array[String] = ["Fireball", "Explosion", "Talisman", "Swords", "Chains"]
const SEED_LIST: Array[int] = [1001, 2026, 101, 777, 4242]

@onready var stage_director: VFXStageDirector = $VFXStageDirector
@onready var ground_reticle: VfxArenaReticle = $GroundReticle
@onready var actors: Node2D = $Actors
@onready var caster: StageKnightCaster = $Actors/StageKnightCaster
@onready var world_root: Node2D = $WorldRoot
@onready var pixel_vfx_layer: PixelVFXLayer = $PixelVFXLayer

@onready var toolbar: HBoxContainer = $DebugHUD/TopMargin/VBox/Toolbar
@onready var btn_cast: Button = $DebugHUD/TopMargin/VBox/Toolbar/BtnCast
@onready var btn_palette: Button = $DebugHUD/TopMargin/VBox/Toolbar/BtnPalette
@onready var btn_seed: Button = $DebugHUD/TopMargin/VBox/Toolbar/BtnSeed
@onready var btn_reset: Button = $DebugHUD/TopMargin/VBox/Toolbar/BtnReset
@onready var status_label: Label = $DebugHUD/TopMargin/VBox/StatusLabel

var _palette_entries: Array[Dictionary] = []
var _skill_buttons: Array[Button] = []
var _dummies: Array[StageTargetDummy] = []
var _selected_skill: int = SkillId.FIREBALL
var _palette_idx: int = 0
var _seed_idx: int = 0
var _cast_count: int = 0
var _cursor_world_pos: Vector2 = VfxSpace.DEFAULT_TARGET_POS
var _has_pointer_moved: bool = false
var _active_effects: Array[Node] = []
var _active_stage_fx: Array[Node] = []
var _bound_fireball_cbs: Dictionary = {}
var _bound_explosion_cbs: Dictionary = {}
var _bound_sword_cbs: Dictionary = {}
var _bound_chains_cbs: Dictionary = {}
var _bound_reset_cbs: Dictionary = {}
var _bound_finish_cbs: Dictionary = {}
var _style_normal: StyleBoxFlat = null
var _style_active_skill: StyleBoxFlat = null


func _ready() -> void:
	var arcane_pal: VfxPalette = VFXPalettes.to_vfx_palette("arcane", 1.45, 1.85, true, -36.0, true, 0.45)
	_palette_entries = [
		{"name": "Native", "palette": null, "accent": Color(1.0, 0.78, 0.35, 1.0)},
		{"name": "Fire", "palette": PALETTE_FIRE, "accent": PALETTE_FIRE.light_color},
		{"name": "Water", "palette": PALETTE_WATER, "accent": PALETTE_WATER.light_color},
		{"name": "Arcane", "palette": arcane_pal, "accent": arcane_pal.light_color},
	]
	if is_instance_valid(pixel_vfx_layer) and is_instance_valid(pixel_vfx_layer.sub_viewport):
		pixel_vfx_layer.sub_viewport.use_hdr_2d = true

	actors.z_index = VfxSpace.Z_ENTITY_YSORT
	ground_reticle.z_index = VfxSpace.Z_GROUND_DECAL
	ground_reticle.global_position = VfxSpace.DEFAULT_TARGET_POS
	for child: Node in actors.get_children():
		if child is StageTargetDummy: _dummies.append(child as StageTargetDummy)
	if is_instance_valid(stage_director):
		stage_director.deterministic_shake_seed = get_current_seed()

	VFXPool.register_world_root(world_root)
	var pre_scenes: Array[PackedScene] = [FIREBALL_LOGIC, FIREBALL_VISUAL, SPARK_LOGIC, SPARK_VISUAL, EXPLOSION_LOGIC, EXPLOSION_VISUAL, TALISMAN_LOGIC, TALISMAN_VISUAL, SWORDS_LOGIC, SWORDS_VISUAL, CHAINS_LOGIC, CHAINS_VISUAL]
	var pre_counts: Array[int] = [4, 16, 2, 2, 2, 2]
	for i: int in range(pre_counts.size()):
		VFXPool.prewarm(pre_scenes[i * 2], pre_counts[i], false)
		VFXPool.prewarm(pre_scenes[i * 2 + 1], pre_counts[i], true)

	_setup_hud_buttons()
	_refresh_reticle_color()
	_refresh_hud()


func _exit_tree() -> void:
	if is_instance_valid(stage_director): stage_director.reset_all()


func _process(_delta: float) -> void:
	_prune_tracking_arrays()
	_refresh_hud()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if not ke.pressed or ke.echo: return
		match ke.keycode:
			KEY_1: select_skill(SkillId.FIREBALL)
			KEY_2: select_skill(SkillId.EXPLOSION)
			KEY_3: select_skill(SkillId.TALISMAN)
			KEY_4: select_skill(SkillId.FLYING_SWORDS)
			KEY_5: select_skill(SkillId.SPIRIT_CHAINS)
			KEY_SPACE: cast_at_current_target()
			KEY_TAB:
				cycle_palette()
				get_viewport().set_input_as_handled()
			KEY_S: cycle_seed()
			KEY_R: reset_arena()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_has_pointer_moved = true
			_cursor_world_pos = get_global_mouse_position()
			ground_reticle.global_position = VfxSpace.clamp_to_arena(_cursor_world_pos)
			cast_at_current_target()
	elif event is InputEventMouseMotion:
		_has_pointer_moved = true
		_cursor_world_pos = get_global_mouse_position()
		ground_reticle.global_position = VfxSpace.clamp_to_arena(_cursor_world_pos)


func select_skill(skill_id: int) -> void:
	_selected_skill = clampi(skill_id, 0, SKILL_NAMES.size() - 1)
	_refresh_button_styles()
	_refresh_hud()


func cycle_palette() -> void:
	set_palette_index(_palette_idx + 1)


func set_palette_index(idx: int) -> void:
	if _palette_entries.is_empty(): return
	_palette_idx = posmod(idx, _palette_entries.size())
	_refresh_reticle_color()
	_refresh_hud()


func cycle_seed() -> void:
	_seed_idx = (_seed_idx + 1) % SEED_LIST.size()
	if is_instance_valid(stage_director):
		stage_director.deterministic_shake_seed = get_current_seed()
	_refresh_hud()


func cast_at_current_target() -> Node:
	return cast_selected_skill(_cursor_world_pos if _has_pointer_moved else VfxSpace.DEFAULT_TARGET_POS)


## 统一技能释放入口（支持多技能同屏并发与多元素对比）
func cast_selected_skill(
	raw_target: Vector2,
	skill_override: int = -1,
	palette_override: VfxPalette = null,
	use_palette_override: bool = false
) -> Node:
	var skill_id: int = _selected_skill if skill_override < 0 else clampi(skill_override, 0, SKILL_NAMES.size() - 1)
	var active_pal: VfxPalette = palette_override if use_palette_override else (_get_palette_entry()["palette"] as VfxPalette)
	var cast_seed: int = get_current_seed() + _cast_count
	_cast_count += 1

	var spawned: Node = null
	match skill_id:
		SkillId.FIREBALL: spawned = _spawn_fireball(raw_target, active_pal, cast_seed)
		SkillId.EXPLOSION: spawned = _spawn_explosion(raw_target, active_pal, cast_seed)
		SkillId.TALISMAN: spawned = _spawn_talisman(raw_target, active_pal, cast_seed)
		SkillId.FLYING_SWORDS: spawned = _spawn_flying_swords(raw_target, active_pal, cast_seed)
		SkillId.SPIRIT_CHAINS: spawned = _spawn_spirit_chains(raw_target, active_pal, cast_seed)
	if is_instance_valid(spawned):
		_register_active_effect(spawned, skill_id != SkillId.FIREBALL)
	_refresh_hud()
	return spawned


## 强制清理并回收所有活跃技能，完整复位环境、相机、施法者与木桩
func reset_arena() -> void:
	if is_instance_valid(world_root):
		for child: Node in world_root.get_children():
			if not is_instance_valid(child) or child.get_meta(&"_in_pool", false): continue
			if child.has_method(&"interrupt_and_recycle"): child.call(&"interrupt_and_recycle")
			elif child.has_method(&"interrupt"): child.call(&"interrupt")
			else: VFXPool.recycle(child)
	_active_effects.clear()
	_active_stage_fx.clear()
	if is_instance_valid(stage_director):
		stage_director.deterministic_shake_seed = get_current_seed()
		stage_director.reset_all()
	if is_instance_valid(caster):
		caster.facing_left = false
		caster.reset_to_idle()
	for dummy: StageTargetDummy in _dummies:
		if is_instance_valid(dummy): dummy.reset_dummy()
	_refresh_hud()


func get_current_seed() -> int:
	return SEED_LIST[clampi(_seed_idx, 0, SEED_LIST.size() - 1)]


## 无参联系表截帧入口（供 tools/render_sheet.ps1 -TriggerMethod 调用）
func demo_cast_fireball() -> void: _demo_cast(SkillId.FIREBALL, 0)
func demo_cast_fireball_ground() -> void:
	set_palette_index(0)
	select_skill(SkillId.FIREBALL)
	_has_pointer_moved = true
	_cursor_world_pos = Vector2(205.0, 194.0)
	cast_selected_skill(_cursor_world_pos, SkillId.FIREBALL)
func demo_cast_fireball_water() -> void: _demo_cast(SkillId.FIREBALL, 2)
func demo_cast_explosion() -> void: _demo_cast(SkillId.EXPLOSION, 0)
func demo_cast_explosion_water() -> void: _demo_cast(SkillId.EXPLOSION, 2)
func demo_cast_talisman() -> void: _demo_cast(SkillId.TALISMAN, 0)
func demo_cast_talisman_water() -> void: _demo_cast(SkillId.TALISMAN, 2)
func demo_cast_flying_swords() -> void: _demo_cast(SkillId.FLYING_SWORDS, 0)
func demo_cast_flying_swords_fire() -> void: _demo_cast(SkillId.FLYING_SWORDS, 1)
func demo_cast_flying_swords_water() -> void: _demo_cast(SkillId.FLYING_SWORDS, 2)
func demo_cast_spirit_chains() -> void: _demo_cast(SkillId.SPIRIT_CHAINS, 0)
func demo_cast_spirit_chains_water() -> void: _demo_cast(SkillId.SPIRIT_CHAINS, 2)
func demo_cast_combo() -> void:
	set_palette_index(0)
	_has_pointer_moved = false
	cast_selected_skill(VfxSpace.DEFAULT_TARGET_POS, SkillId.TALISMAN)
	cast_selected_skill(Vector2(260.0, 212.0), SkillId.EXPLOSION)
	cast_selected_skill(VfxSpace.DEFAULT_TARGET_POS, SkillId.FIREBALL)


func _demo_cast(skill_id: int, pal_idx: int) -> void:
	set_palette_index(pal_idx)
	select_skill(skill_id)
	_has_pointer_moved = false
	cast_selected_skill(VfxSpace.DEFAULT_TARGET_POS, skill_id)


func _aim_caster(raw_target: Vector2, charge_t: float, cast_t: float) -> Vector2:
	var grounded: Vector2 = VfxSpace.clamp_to_arena(raw_target)
	ground_reticle.global_position = grounded
	if is_instance_valid(caster):
		caster.facing_left = (grounded.x < caster.global_position.x - 4.0)
		caster.play_preset(&"cast_staff", charge_t, cast_t)
	return grounded


func _spawn_fireball(raw_target: Vector2, active_pal: VfxPalette, cast_seed: int) -> GreatFireball:
	var grounded: Vector2 = VfxSpace.clamp_to_arena(raw_target)
	ground_reticle.global_position = grounded
	caster.facing_left = (grounded.x < caster.global_position.x - 4.0)
	var accent: Color = active_pal.light_color if active_pal != null else (_get_palette_entry()["accent"] as Color)
	caster.ghost_color = Color(accent.r, accent.g, accent.b, 0.55)
	caster.play_pose_track(KnightRigSolver.build_preset_track(&"cast_fire", 0.20, 0.45), 0.0)
	var origin: Vector2 = caster.get_cast_origin_world()
	var aim_dir: Vector2 = grounded - origin
	var norm_dir: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 1.0 else Vector2.RIGHT
	var fb: GreatFireball = VFXPool.spawn_paired(FIREBALL_LOGIC, FIREBALL_VISUAL, origin, norm_dir, {
		"caster": caster, "vfx_layer": pixel_vfx_layer, "palette": active_pal, "seed": cast_seed,
		"target_pos": grounded, "ground_y": grounded.y,
	}) as GreatFireball
	if is_instance_valid(fb):
		_bind_director_guarded(fb)
		var fid: int = fb.get_instance_id()
		if not _bound_fireball_cbs.has(fid): _bound_fireball_cbs[fid] = _on_fireball_exploded.bind(fb)
		var cb: Callable = _bound_fireball_cbs[fid] as Callable
		if not fb.exploded.is_connected(cb): fb.exploded.connect(cb)
	return fb


func _spawn_explosion(raw_target: Vector2, active_pal: VfxPalette, cast_seed: int) -> ExplosionLogic:
	var grounded: Vector2 = _aim_caster(raw_target, 0.35, 0.55)
	var exp_node: ExplosionLogic = VFXPool.spawn_paired(EXPLOSION_LOGIC, EXPLOSION_VISUAL, grounded, Vector2.RIGHT, {"palette": active_pal, "seed": cast_seed}) as ExplosionLogic
	if is_instance_valid(exp_node): _bind_stage_hit(exp_node, &"detonation_hit", _bound_explosion_cbs, _on_explosion_detonation_hit)
	return exp_node


func _spawn_talisman(raw_target: Vector2, active_pal: VfxPalette, cast_seed: int) -> TalismanArrayLogic:
	var grounded: Vector2 = _aim_caster(raw_target, 0.55, 0.90)
	var tal_node: TalismanArrayLogic = VFXPool.spawn_paired(TALISMAN_LOGIC, TALISMAN_VISUAL, grounded, Vector2.RIGHT, {"caster": caster, "palette": active_pal, "seed": cast_seed, "light_scale": 1.0, "flip": false, "speed_scale": 1.0}) as TalismanArrayLogic
	if is_instance_valid(tal_node):
		var had_cb: bool = _bound_reset_cbs.has(tal_node.get_instance_id())
		_bind_director_guarded(tal_node)
		if not had_cb: tal_node.apply_palette(active_pal)
	return tal_node


func _spawn_flying_swords(raw_target: Vector2, active_pal: VfxPalette, cast_seed: int) -> FlyingSwordsLogic:
	var grounded: Vector2 = _aim_caster(raw_target, 0.35, 0.70)
	var origin: Vector2 = caster.global_position if is_instance_valid(caster) else VfxSpace.DEFAULT_CASTER_POS
	var aim_dir: Vector2 = grounded - origin
	var norm_dir: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 1.0 else Vector2.RIGHT
	var fs_node: FlyingSwordsLogic = VFXPool.spawn_paired(SWORDS_LOGIC, SWORDS_VISUAL, origin, norm_dir, {"caster": caster, "caster_pos": origin, "target_pos": grounded, "palette": active_pal, "seed": cast_seed, "light_scale": 1.0, "flip": false, "speed_scale": 1.0}) as FlyingSwordsLogic
	if is_instance_valid(fs_node): _bind_stage_hit(fs_node, &"sword_hit", _bound_sword_cbs, _on_flying_sword_hit)
	return fs_node


func _spawn_spirit_chains(raw_target: Vector2, active_pal: VfxPalette, cast_seed: int) -> SpiritChainsLogic:
	var grounded: Vector2 = _aim_caster(raw_target, 0.45, 0.85)
	var sc_node: SpiritChainsLogic = VFXPool.spawn_paired(CHAINS_LOGIC, CHAINS_VISUAL, grounded, Vector2.RIGHT, {"caster": caster, "target_pos": grounded, "palette": active_pal, "seed": cast_seed, "light_scale": 1.0, "flip": false, "speed_scale": 1.0}) as SpiritChainsLogic
	if is_instance_valid(sc_node): _bind_stage_hit(sc_node, &"chains_hit", _bound_chains_cbs, _on_spirit_chains_hit)
	return sc_node


func _bind_stage_hit(node: Node, sig: StringName, cbs: Dictionary, handler: Callable) -> void:
	var nid: int = node.get_instance_id()
	var first_bind: bool = not cbs.has(nid)
	_bind_director_guarded(node)
	if first_bind and node.has_method(&"sync_initial_stage_requests"): node.call(&"sync_initial_stage_requests")
	if first_bind: cbs[nid] = handler.bind(node)
	var cb: Callable = cbs[nid] as Callable
	if not node.is_connected(sig, cb): node.connect(sig, cb)


func _bind_director_guarded(source: Node) -> void:
	if not is_instance_valid(source) or not is_instance_valid(stage_director): return
	stage_director.bind_vfx_signals(source)
	if not source.has_signal(&"reset_environment_requested"): return
	var dir_reset: Callable = stage_director.reset_all
	if source.is_connected(&"reset_environment_requested", dir_reset): source.disconnect(&"reset_environment_requested", dir_reset)
	var sid: int = source.get_instance_id()
	if not _bound_reset_cbs.has(sid): _bound_reset_cbs[sid] = _on_effect_reset_requested.bind(source)
	var guarded_cb: Callable = _bound_reset_cbs[sid] as Callable
	if not source.is_connected(&"reset_environment_requested", guarded_cb): source.connect(&"reset_environment_requested", guarded_cb)


func _register_active_effect(node: Node, is_stage_fx: bool) -> void:
	if not _active_effects.has(node): _active_effects.append(node)
	if is_stage_fx and not _active_stage_fx.has(node): _active_stage_fx.append(node)
	if not node.has_signal(&"pool_finished"): return
	var nid: int = node.get_instance_id()
	if not _bound_finish_cbs.has(nid): _bound_finish_cbs[nid] = _on_effect_pool_finished
	var cb: Callable = _bound_finish_cbs[nid] as Callable
	if not node.is_connected(&"pool_finished", cb): node.connect(&"pool_finished", cb)


func _on_effect_pool_finished(node: Node) -> void:
	_active_effects.erase(node)
	var was_stage_fx: bool = _active_stage_fx.has(node)
	_active_stage_fx.erase(node)
	_prune_tracking_arrays()
	if was_stage_fx and _active_stage_fx.is_empty() and is_instance_valid(stage_director): stage_director.reset_all()


func _on_effect_reset_requested(node: Node) -> void:
	_active_stage_fx.erase(node)
	_prune_tracking_arrays()
	if _active_stage_fx.is_empty() and is_instance_valid(stage_director): stage_director.reset_all()


func _on_fireball_exploded(_hit_pos: Vector2, hit_target: Node, fb: GreatFireball) -> void:
	if not (hit_target is StageTargetDummy) or not is_instance_valid(fb): return
	var dummy: StageTargetDummy = hit_target as StageTargetDummy
	var impact_cue: VFXHitCue = null
	for cue: VFXHitCue in fb.get_timing().get_sorted_hits():
		if cue.tag == &"impact":
			impact_cue = cue
			break
	var skin: StringName = _infer_skin(fb.get_active_palette())
	if impact_cue != null: dummy.apply_hit_cue(impact_cue, skin)
	else: dummy.hit({"push": 1.6, "skin": skin})


func _on_explosion_detonation_hit(center: Vector2, _radius: float, hit_targets: Array[Node], exp_node: ExplosionLogic) -> void:
	var cue: VFXHitCue = exp_node.get_detonation_cue() if is_instance_valid(exp_node) else null
	var skin: StringName = _infer_skin(_get_palette_entry()["palette"] as VfxPalette)
	if cue == null: cue = VFXTiming.create_cue(0.0, 0.09, 11.0, 0.85, &"detonate", 3.2, skin)
	_apply_dummy_hits(center, hit_targets, cue, skin)


func _on_flying_sword_hit(_hit_idx: int, hit_pos: Vector2, hit_targets: Array[Node], cue: VFXHitCue, fs_node: FlyingSwordsLogic) -> void:
	_apply_dummy_hits(hit_pos, hit_targets, cue, _infer_skin(fs_node.get_active_palette() if is_instance_valid(fs_node) else null))


func _on_spirit_chains_hit(center: Vector2, hit_targets: Array[Node], cue: VFXHitCue, sc_node: SpiritChainsLogic) -> void:
	_apply_dummy_hits(center, hit_targets, cue, _infer_skin(sc_node.get_active_palette() if is_instance_valid(sc_node) else null))


func _apply_dummy_hits(center: Vector2, hit_targets: Array[Node], cue: VFXHitCue, skin: StringName) -> void:
	for target: Node in hit_targets:
		if target is StageTargetDummy:
			var dummy: StageTargetDummy = target as StageTargetDummy
			dummy.facing_left = dummy.global_position.x < center.x
			dummy.apply_hit_cue(cue, skin)


func _infer_skin(pal: VfxPalette) -> StringName:
	if pal == null: return &"char"
	var p_name: String = pal.resource_path.get_file().get_basename().to_lower()
	if p_name.contains("water") or p_name.contains("ice") or p_name.contains("frost"): return &"ice"
	if p_name.contains("arcane") or p_name.contains("shadow") or p_name.contains("dark"): return &"shadow"
	if p_name.contains("thunder") or p_name.contains("volt") or p_name.contains("lightning"): return &"shock"
	if p_name.contains("poison") or p_name.contains("toxic"): return &"poison"
	return &"ice" if pal.light_color.b > pal.light_color.r + 0.15 else &"char"


func _prune_tracking_arrays() -> void:
	for arr: Array[Node] in [_active_effects, _active_stage_fx]:
		for i: int in range(arr.size() - 1, -1, -1):
			var n: Node = arr[i]
			if not is_instance_valid(n) or n.get_meta(&"_in_pool", false): arr.remove_at(i)


func _setup_hud_buttons() -> void:
	_style_normal = _make_btn_style(Color(0.11, 0.10, 0.16, 0.88), Color(0.28, 0.25, 0.36, 0.92))
	var hover_sb: StyleBoxFlat = _make_btn_style(Color(0.19, 0.17, 0.27, 0.94), Color(0.55, 0.49, 0.68, 1.0))
	var press_sb: StyleBoxFlat = _make_btn_style(Color(0.32, 0.24, 0.16, 0.96), Color(1.0, 0.78, 0.35, 1.0))
	_style_active_skill = _make_btn_style(Color(0.26, 0.20, 0.14, 0.96), Color(1.0, 0.78, 0.35, 1.0))
	_skill_buttons.clear()
	var all_btns: Array[Button] = [btn_cast, btn_palette, btn_seed, btn_reset]
	for i: int in range(SKILL_NAMES.size()):
		var btn: Button = toolbar.get_node_or_null("BtnSkill%d" % (i + 1)) as Button
		if is_instance_valid(btn):
			_skill_buttons.append(btn)
			all_btns.append(btn)
			btn.pressed.connect(select_skill.bind(i))
	for btn: Button in all_btns:
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
		btn.add_theme_font_size_override(&"font_size", 8)
		btn.add_theme_stylebox_override(&"normal", _style_normal)
		btn.add_theme_stylebox_override(&"hover", hover_sb)
		btn.add_theme_stylebox_override(&"pressed", press_sb)
		btn.add_theme_color_override(&"font_color", Color(0.92, 0.90, 0.95, 1.0))
		btn.add_theme_color_override(&"font_hover_color", Color(1.0, 0.98, 0.92, 1.0))
	btn_cast.pressed.connect(cast_at_current_target)
	btn_palette.pressed.connect(cycle_palette)
	btn_seed.pressed.connect(cycle_seed)
	btn_reset.pressed.connect(reset_arena)
	_refresh_button_styles()


func _refresh_button_styles() -> void:
	for i: int in range(_skill_buttons.size()):
		var is_sel: bool = (i == _selected_skill)
		_skill_buttons[i].add_theme_stylebox_override(&"normal", _style_active_skill if is_sel else _style_normal)
		_skill_buttons[i].add_theme_color_override(&"font_color", Color(1.0, 0.88, 0.56, 1.0) if is_sel else Color(0.86, 0.84, 0.90, 0.92))


func _refresh_reticle_color() -> void:
	if not is_instance_valid(ground_reticle): return
	var accent: Color = _get_palette_entry()["accent"] as Color
	ground_reticle.reticle_color = Color(accent.r, accent.g, accent.b, 0.85)


func _refresh_hud() -> void:
	var entry: Dictionary = _get_palette_entry()
	var accent: Color = entry["accent"] as Color
	if is_instance_valid(btn_palette):
		btn_palette.text = "[Tab]%s" % String(entry["name"])
		btn_palette.add_theme_color_override(&"font_color", Color(accent.r, accent.g, accent.b, 1.0))
	if is_instance_valid(btn_seed): btn_seed.text = "[S]%d" % get_current_seed()
	if is_instance_valid(status_label):
		status_label.text = "LMB/Space: Cast | Active: [%d] %s | VFX: %d | Pool(FB/EX/TA/FS/SC): %d/%d/%d/%d/%d" % [
			_selected_skill + 1, SKILL_NAMES[_selected_skill], _active_effects.size(),
			VFXPool.get_pool_count(FIREBALL_LOGIC), VFXPool.get_pool_count(EXPLOSION_LOGIC), VFXPool.get_pool_count(TALISMAN_LOGIC), VFXPool.get_pool_count(SWORDS_LOGIC), VFXPool.get_pool_count(CHAINS_LOGIC),
		]


func _get_palette_entry() -> Dictionary:
	return _palette_entries[clampi(_palette_idx, 0, _palette_entries.size() - 1)] if not _palette_entries.is_empty() else {"name": "Native", "palette": null, "accent": Color(1.0, 0.78, 0.35, 1.0)}


static func _make_btn_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.content_margin_left = 3.0
	sb.content_margin_right = 3.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 1.0
	return sb
