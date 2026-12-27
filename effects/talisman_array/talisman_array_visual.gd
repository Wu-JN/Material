class_name TalismanArrayVisual
extends Node2D

## 镇妖符阵纯视觉节点（三层 Color / Soft / Light 严格分离，挂入 PixelVFXLayer 离屏 SubViewport）
## 驱动法阵、冲击波、68+1 符箓、微涟漪与 10 组确定性 GPUParticles2D（总计 778 粒子）。

signal pool_finished(node: Node)

const DEFAULT_PALETTE_RES: VfxPalette = preload("./talisman_array_palette.tres")
const FORMATION_DIAMETER: float = 208.0
const SHOCKWAVE_DIAMETER: float = 264.0
const RAIN_CARD_PX: Vector2 = Vector2(11.0, 20.0)
const MASTER_CARD_PX: Vector2 = Vector2(26.0, 44.0)
const PARTICLES_FINISH_TIME: float = 3.50

@onready var formation_color_rect: ColorRect = $ColorLayer/FormationGroundColor/FormationColorRect
@onready var shockwave_color_rect: ColorRect = $ColorLayer/ShockwaveColorPivot/ShockwaveColorRect
@onready var back_cards_color: MultiMeshInstance2D = $ColorLayer/BackCardsColor
@onready var master_card_color: ColorRect = $ColorLayer/MasterCardColor
@onready var front_cards_color: MultiMeshInstance2D = $ColorLayer/FrontCardsColor
@onready var aura_embers_color: GPUParticles2D = $ColorLayer/AuraEmbersColor
@onready var impact_sparks_color: GPUParticles2D = $ColorLayer/ImpactSparksColor
@onready var detonate_burst_color: GPUParticles2D = $ColorLayer/DetonateBurstColor
@onready var ash_drifters_color: GPUParticles2D = $ColorLayer/AshDriftersColor
@onready var detonate_smoke_soft: GPUParticles2D = $SoftLayer/DetonateSmokeSoft
@onready var formation_light_rect: ColorRect = $LightLayer/FormationGroundLight/FormationLightRect
@onready var ripples_light: MultiMeshInstance2D = $LightLayer/RipplesLight
@onready var shockwave_light_rect: ColorRect = $LightLayer/ShockwaveLightPivot/ShockwaveLightRect
@onready var master_beam_pivot: Node2D = $LightLayer/MasterBeamPivot
@onready var master_beam_light: TextureRect = $LightLayer/MasterBeamPivot/MasterBeamLight
@onready var back_cards_light: MultiMeshInstance2D = $LightLayer/BackCardsLight
@onready var master_card_light: ColorRect = $LightLayer/MasterCardLight
@onready var front_cards_light: MultiMeshInstance2D = $LightLayer/FrontCardsLight
@onready var rain_streaks_light: GPUParticles2D = $LightLayer/RainStreaksLight
@onready var aura_embers_light: GPUParticles2D = $LightLayer/AuraEmbersLight
@onready var impact_sparks_light: GPUParticles2D = $LightLayer/ImpactSparksLight
@onready var detonate_burst_light: GPUParticles2D = $LightLayer/DetonateBurstLight
@onready var ash_embers_light: GPUParticles2D = $LightLayer/AshEmbersLight

var _card_field: TalismanCardField = TalismanCardField.new()
var _active_palette: VfxPalette = DEFAULT_PALETTE_RES
var _light_scale: float = 1.0
var _seed: int = 101
var _last_elapsed: float = 0.0
var _color_mats: Array[ShaderMaterial] = []
var _light_mats: Array[ShaderMaterial] = []
var _all_custom_mats: Array[ShaderMaterial] = []
var _all_particles: Array[GPUParticles2D] = []
var _form_c: ShaderMaterial = null
var _form_l: ShaderMaterial = null
var _sw_c: ShaderMaterial = null
var _sw_l: ShaderMaterial = null
var _back_c: ShaderMaterial = null
var _back_l: ShaderMaterial = null
var _front_c: ShaderMaterial = null
var _front_l: ShaderMaterial = null
var _master_c: ShaderMaterial = null
var _master_l: ShaderMaterial = null
var _ripples_l: ShaderMaterial = null
var _smoke_soft: ShaderMaterial = null
var _beam_l: ShaderMaterial = null


func _ready() -> void:
	_apply_space_contract()
	_collect_and_duplicate_materials()
	_build_and_assign_textures()
	_lock_nearest_filters()
	_card_field.bind_nodes(back_cards_color, back_cards_light, front_cards_color, front_cards_light, ripples_light, master_card_color, master_card_light, master_beam_pivot, master_beam_light)
	apply_palette(null)
	deactivate_to_pool()


## 严格 4 步出池防拉丝激活顺序
func activate_from_pool(data: Dictionary) -> void:
	if data.has("position"):
		global_position = data["position"] as Vector2
	rotation = 0.0
	scale = Vector2(-1.0 if (bool(data["flip"]) if data.has("flip") else false) else 1.0, 1.0)
	_seed = VFXSeed.resolve_seed(data, 101)
	_light_scale = float(data["light_scale"]) if data.has("light_scale") else 1.0
	_last_elapsed = 0.0
	_reset_shader_uniforms()
	_card_field.setup_seed(_seed)
	apply_palette(_resolve_palette(data))
	VFXSeed.apply_particle_seeds(self, _seed)
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	for rect: ColorRect in [formation_color_rect, formation_light_rect, shockwave_color_rect, shockwave_light_rect]:
		rect.visible = true
	for gp: GPUParticles2D in _all_particles:
		gp.restart()
		gp.emitting = false
	aura_embers_color.emitting = true
	aura_embers_light.emitting = true


## 动态注入色板与元素手感；传 null 安全复原默认道符配色
func apply_palette(palette: VfxPalette) -> void:
	var eff: VfxPalette = palette if palette != null else DEFAULT_PALETTE_RES
	_active_palette = eff
	if eff == null:
		return
	var ramp_steps: int = maxi(2, eff.get_color_count())
	var energy_ratio: float = clampf(eff.light_energy / 1.4, 0.35, 1.5) * maxf(0.0, _light_scale)
	var light_hdr: float = clampf(eff.glow_intensity, 0.85, 1.80)
	var turb: float = eff.noise_turbulence if eff.override_noise_turbulence else 0.45
	for sm: ShaderMaterial in _all_custom_mats:
		if eff.color_ramp != null:
			sm.set_shader_parameter(&"color_ramp", eff.color_ramp)
		sm.set_shader_parameter(&"ramp_steps", ramp_steps)
		sm.set_shader_parameter(&"light_color", eff.light_color)
		sm.set_shader_parameter(&"noise_turbulence", turb)
	for sm: ShaderMaterial in _color_mats:
		sm.set_shader_parameter(&"hdr_scale", 1.0)
	if _smoke_soft != null:
		eff.apply_to_shader(_smoke_soft)
		_smoke_soft.set_shader_parameter(&"hdr_scale", 1.0)
		_smoke_soft.set_shader_parameter(&"alpha_scale", 0.52)
		_smoke_soft.set_shader_parameter(&"translucent", true)
	for sm: ShaderMaterial in _light_mats:
		sm.set_shader_parameter(&"hdr_scale", light_hdr)
	_set_light_strength(_form_l, 0.48 * energy_ratio)
	_set_light_strength(_back_l, 0.32 * energy_ratio)
	_set_light_strength(_front_l, 0.32 * energy_ratio)
	_set_light_strength(_master_l, 0.36 * energy_ratio)
	_set_light_strength(_sw_l, 0.52 * energy_ratio)
	_set_light_strength(_ripples_l, 0.42 * energy_ratio)
	_set_light_strength(_beam_l, 0.72 * maxf(energy_ratio, 0.78 * maxf(0.0, _light_scale)), light_hdr)
	if _beam_l != null:
		if eff.color_ramp != null:
			_beam_l.set_shader_parameter(&"color_ramp", eff.color_ramp)
		_beam_l.set_shader_parameter(&"ramp_steps", ramp_steps)
		_beam_l.set_shader_parameter(&"light_color", eff.light_color)
	_apply_particles_palette(eff, energy_ratio, light_hdr)


## 由逻辑节点逐帧同步显式时钟与四段动画进度
func sync_timeline(elapsed: float, _phase: int, _speed_scale: float = 1.0) -> void:
	_last_elapsed = elapsed
	var unfold_p: float = 1.0 - pow(1.0 - clampf(elapsed / 0.60, 0.0, 1.0), 4.0)
	var charge_p: float = _smoothstep(2.36, 2.54, elapsed) * (1.0 - _smoothstep(2.58, 2.90, elapsed))
	var burst_p: float = clampf((elapsed - 2.52) / 0.52, 0.0, 1.0)
	var dissolve_p: float = clampf((elapsed - 2.84) / 0.54, 0.0, 1.0)
	for sm: ShaderMaterial in _all_custom_mats:
		sm.set_shader_parameter(&"anim_time", elapsed)
	if _beam_l != null:
		_beam_l.set_shader_parameter(&"anim_time", elapsed)
	_set_formation_uniforms(unfold_p, dissolve_p, charge_p)
	_set_shockwave_uniforms(burst_p)
	_card_field.update(elapsed)
	if elapsed >= 2.26 and rain_streaks_light.emitting:
		rain_streaks_light.emitting = false
	if elapsed >= 2.34 and impact_sparks_color.emitting:
		impact_sparks_color.emitting = false
		impact_sparks_light.emitting = false
	if elapsed >= 2.45 and aura_embers_color.emitting:
		aura_embers_color.emitting = false
		aura_embers_light.emitting = false


## 响应逻辑层的阶段性爆发事件
func trigger_stage_event(event_tag: StringName, _elapsed: float) -> void:
	match event_tag:
		&"rain_start":
			_fire_emitters([rain_streaks_light, impact_sparks_color, impact_sparks_light])
		&"detonate":
			_fire_emitters([detonate_burst_color, detonate_burst_light, detonate_smoke_soft])
		&"dissolve_start":
			_fire_emitters([ash_drifters_color, ash_embers_light])


## 立即停止并清零所有视觉与粒子，准备入池休眠
func deactivate_to_pool() -> void:
	for gp: GPUParticles2D in _all_particles:
		gp.emitting = false
		gp.restart()
		gp.emitting = false
	_card_field.reset_all()
	_reset_shader_uniforms()
	for rect: ColorRect in [formation_color_rect, formation_light_rect, shockwave_color_rect, shockwave_light_rect]:
		rect.visible = false
	_last_elapsed = 0.0
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED


## 供逻辑节点判定粒子是否已完成消散
func is_particles_finished() -> bool:
	return _last_elapsed >= PARTICLES_FINISH_TIME


## 供验证脚本读取当前符阵快照
func get_card_field_snapshot() -> Dictionary:
	return _card_field.get_debug_snapshot()


func _collect_and_duplicate_materials() -> void:
	_all_particles = [aura_embers_color, impact_sparks_color, detonate_burst_color, ash_drifters_color, detonate_smoke_soft, rain_streaks_light, aura_embers_light, impact_sparks_light, detonate_burst_light, ash_embers_light]
	for gp: GPUParticles2D in _all_particles:
		if gp.process_material is ParticleProcessMaterial:
			gp.process_material = gp.process_material.duplicate() as ParticleProcessMaterial
		if gp.material is ShaderMaterial:
			gp.material = gp.material.duplicate() as ShaderMaterial
	_form_c = _dup_item_mat(formation_color_rect)
	_form_l = _dup_item_mat(formation_light_rect)
	_sw_c = _dup_item_mat(shockwave_color_rect)
	_sw_l = _dup_item_mat(shockwave_light_rect)
	_back_c = _dup_item_mat(back_cards_color)
	_back_l = _dup_item_mat(back_cards_light)
	_front_c = _dup_item_mat(front_cards_color)
	_front_l = _dup_item_mat(front_cards_light)
	_master_c = _dup_item_mat(master_card_color)
	_master_l = _dup_item_mat(master_card_light)
	_ripples_l = _dup_item_mat(ripples_light)
	_smoke_soft = detonate_smoke_soft.material as ShaderMaterial
	_beam_l = _dup_item_mat(master_beam_light)
	_color_mats = [_form_c, _sw_c, _back_c, _front_c, _master_c]
	_light_mats = [_form_l, _sw_l, _back_l, _front_l, _master_l, _ripples_l]
	_all_custom_mats = _color_mats + _light_mats
	for sm: ShaderMaterial in [_form_c, _form_l]:
		sm.set_shader_parameter(&"pixel_grid", VfxSpace.circle_to_ground_ellipse(FORMATION_DIAMETER))
	for sm: ShaderMaterial in [_sw_c, _sw_l]:
		sm.set_shader_parameter(&"pixel_grid", VfxSpace.circle_to_ground_ellipse(SHOCKWAVE_DIAMETER))
	for sm: ShaderMaterial in [_back_c, _back_l, _front_c, _front_l]:
		sm.set_shader_parameter(&"card_px_size", RAIN_CARD_PX)
		sm.set_shader_parameter(&"use_instance_custom", true)
	for sm: ShaderMaterial in [_master_c, _master_l]:
		sm.set_shader_parameter(&"card_px_size", MASTER_CARD_PX)
		sm.set_shader_parameter(&"use_instance_custom", false)


func _build_and_assign_textures() -> void:
	var tex_px2: ImageTexture = _make_solid_tex(2, 2, Color.WHITE)
	var tex_ash: ImageTexture = _make_solid_tex(2, 1, Color.WHITE)
	for gp: GPUParticles2D in [aura_embers_color, aura_embers_light, impact_sparks_color, impact_sparks_light, detonate_burst_color, detonate_burst_light]:
		gp.texture = tex_px2
	ash_drifters_color.texture = tex_ash
	ash_embers_light.texture = tex_ash
	rain_streaks_light.texture = _make_streak_tex()
	detonate_smoke_soft.texture = _make_smoke_tex()
	master_beam_light.texture = _make_beam_tex()


func _apply_space_contract() -> void:
	for p: String in ["ColorLayer", "SoftLayer", "LightLayer"]:
		(get_node(p) as Node2D).z_index = 0
	for p: String in ["ColorLayer/FormationGroundColor", "LightLayer/FormationGroundLight", "ColorLayer/ShockwaveColorPivot", "LightLayer/ShockwaveLightPivot"]:
		(get_node(p) as Node2D).scale = VfxSpace.GROUND_SCALE
	var z_map: Dictionary = {
		"ColorLayer/FormationGroundColor": VfxSpace.Z_GROUND_DECAL,
		"LightLayer/FormationGroundLight": VfxSpace.Z_GROUND_DECAL + 1,
		"LightLayer/RipplesLight": VfxSpace.Z_GROUND_DECAL + 2,
		"ColorLayer/ShockwaveColorPivot": VfxSpace.Z_GROUND_DECAL + 3,
		"LightLayer/ShockwaveLightPivot": VfxSpace.Z_GROUND_DECAL + 4,
		"ColorLayer/BackCardsColor": VfxSpace.Z_ENTITY_YSORT,
		"LightLayer/BackCardsLight": VfxSpace.Z_ENTITY_YSORT + 1,
		"ColorLayer/MasterCardColor": VfxSpace.Z_ENTITY_YSORT + 2,
		"LightLayer/MasterCardLight": VfxSpace.Z_ENTITY_YSORT + 3,
		"ColorLayer/FrontCardsColor": VfxSpace.Z_ENTITY_YSORT + 4,
		"LightLayer/FrontCardsLight": VfxSpace.Z_ENTITY_YSORT + 5,
		"SoftLayer/DetonateSmokeSoft": VfxSpace.Z_AIRBORNE,
		"ColorLayer/AuraEmbersColor": VfxSpace.Z_AIRBORNE + 1,
		"ColorLayer/ImpactSparksColor": VfxSpace.Z_AIRBORNE + 1,
		"ColorLayer/DetonateBurstColor": VfxSpace.Z_AIRBORNE + 1,
		"ColorLayer/AshDriftersColor": VfxSpace.Z_AIRBORNE + 1,
		"LightLayer/MasterBeamPivot": VfxSpace.Z_AIRBORNE + 2,
		"LightLayer/RainStreaksLight": VfxSpace.Z_AIRBORNE + 3,
		"LightLayer/AuraEmbersLight": VfxSpace.Z_AIRBORNE + 3,
		"LightLayer/ImpactSparksLight": VfxSpace.Z_AIRBORNE + 3,
		"LightLayer/DetonateBurstLight": VfxSpace.Z_AIRBORNE + 3,
		"LightLayer/AshEmbersLight": VfxSpace.Z_AIRBORNE + 3,
	}
	for p: String in z_map.keys():
		(get_node(p) as CanvasItem).z_index = int(z_map[p])

func _lock_nearest_filters() -> void:
	var items: Array[CanvasItem] = [
		formation_color_rect, shockwave_color_rect, back_cards_color, master_card_color,
		front_cards_color, formation_light_rect, ripples_light, shockwave_light_rect,
		master_beam_light, back_cards_light, master_card_light, front_cards_light,
	]
	for item: CanvasItem in items:
		if is_instance_valid(item):
			item.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for gp: GPUParticles2D in _all_particles:
		gp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _apply_particles_palette(eff: VfxPalette, energy_ratio: float, light_hdr: float) -> void:
	var ramp_tex: GradientTexture1D = eff.get_particle_ramp_texture()
	var rain_ramp: GradientTexture1D = _build_sub_ramp(eff, [0.96, 0.78, 0.56], [1.0, 0.78, 0.0])
	var smoke_ramp: GradientTexture1D = _build_sub_ramp(eff, [0.42, 0.22, 0.06], [0.62, 0.34, 0.0])
	var gy_raw: float = eff.particle_gravity_y if eff.override_particle_gravity else -42.0
	var drift_gy: float = clampf(gy_raw * 0.25, -55.0, 58.0) if gy_raw > 0.0 else clampf(gy_raw, -60.0, 60.0)
	var spark_gy: float = 140.0 + (gy_raw * 0.40 if eff.override_particle_gravity else 0.0)
	var snap_tex: ImageTexture = eff.get_snap_palette_texture()
	var rain_energy: float = maxf(energy_ratio, 0.75 * maxf(0.0, _light_scale))
	for gp: GPUParticles2D in _all_particles:
		var ppm: ParticleProcessMaterial = gp.process_material as ParticleProcessMaterial
		if ppm != null:
			if gp == rain_streaks_light and rain_ramp != null:
				ppm.color_ramp = rain_ramp
			elif gp == detonate_smoke_soft and smoke_ramp != null:
				ppm.color_ramp = smoke_ramp
			elif ramp_tex != null:
				ppm.color_ramp = ramp_tex
			ppm.gravity = Vector3(0.0, 260.0 if gp == rain_streaks_light else (drift_gy if gp in [aura_embers_color, aura_embers_light, detonate_smoke_soft, ash_drifters_color, ash_embers_light] else spark_gy), 0.0)
		var sm: ShaderMaterial = gp.material as ShaderMaterial
		if sm == null:
			continue
		if gp == rain_streaks_light:
			_set_light_strength(sm, 0.48 * rain_energy, light_hdr)
		elif gp in [aura_embers_light, impact_sparks_light, detonate_burst_light, ash_embers_light]:
			_set_light_strength(sm, 0.58 * energy_ratio, light_hdr)
		else:
			sm.set_shader_parameter(&"hdr_scale", 1.0)
			if gp == detonate_smoke_soft:
				sm.set_shader_parameter(&"alpha_scale", 0.52)
				sm.set_shader_parameter(&"translucent", true)
			elif snap_tex != null:
				sm.set_shader_parameter(&"palette_tex", snap_tex)
				sm.set_shader_parameter(&"palette_size", eff.get_color_count())


func _reset_shader_uniforms() -> void:
	var seed_f: float = float(_seed % 997) * 0.137
	for sm: ShaderMaterial in _all_custom_mats:
		sm.set_shader_parameter(&"anim_time", 0.0)
	if _beam_l != null:
		_beam_l.set_shader_parameter(&"anim_time", 0.0)
		_beam_l.set_shader_parameter(&"beam_alpha", 0.0)
	for sm: ShaderMaterial in [_form_c, _form_l, _sw_c, _sw_l]:
		sm.set_shader_parameter(&"seed_offset", seed_f)
	_set_formation_uniforms(0.0, 0.0, 0.0)
	_set_shockwave_uniforms(0.0)


func _resolve_palette(data: Dictionary) -> VfxPalette:
	if data.has("palette") and data["palette"] is VfxPalette:
		return data["palette"] as VfxPalette
	if data.has("palette_preset") and VFXPalettes.has_preset(String(data["palette_preset"])):
		return VFXPalettes.to_vfx_palette(String(data["palette_preset"]), 1.35, 1.65, true, -36.0, true, 0.45)
	return DEFAULT_PALETTE_RES


func _set_formation_uniforms(unfold_p: float, dissolve_p: float, charge_p: float) -> void:
	for sm: ShaderMaterial in [_form_c, _form_l]:
		if sm != null:
			sm.set_shader_parameter(&"unfold_progress", unfold_p)
			sm.set_shader_parameter(&"dissolve_progress", dissolve_p)
			sm.set_shader_parameter(&"charge_boost", charge_p)


func _set_shockwave_uniforms(burst_p: float) -> void:
	for sm: ShaderMaterial in [_sw_c, _sw_l]:
		if sm != null:
			sm.set_shader_parameter(&"burst_progress", burst_p)


static func _fire_emitters(list: Array[GPUParticles2D]) -> void:
	for gp: GPUParticles2D in list:
		gp.restart()
		gp.emitting = true


static func _set_light_strength(sm: ShaderMaterial, strength: float, hdr: float = -1.0) -> void:
	if sm == null:
		return
	sm.set_shader_parameter(&"light_strength", strength)
	if hdr >= 0.0:
		sm.set_shader_parameter(&"hdr_scale", hdr)


static func _dup_item_mat(item: CanvasItem) -> ShaderMaterial:
	if not is_instance_valid(item) or not (item.material is ShaderMaterial):
		return null
	var dup: ShaderMaterial = (item.material as ShaderMaterial).duplicate() as ShaderMaterial
	item.material = dup
	return dup


static func _make_solid_tex(w: int, h: int, col: Color) -> ImageTexture:
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(col)
	return ImageTexture.create_from_image(img)


static func _make_streak_tex() -> ImageTexture:
	var img: Image = Image.create(1, 12, false, Image.FORMAT_RGBA8)
	for y: int in range(12):
		var a: float = 1.0 if y >= 8 else clampf(pow(float(y + 1) / 8.0, 1.15), 0.22, 0.92)
		img.set_pixel(0, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


static func _make_smoke_tex() -> ImageTexture:
	var img: Image = Image.create(3, 3, false, Image.FORMAT_RGBA8)
	for y: int in range(3):
		for x: int in range(3):
			var d: int = absi(x - 1) + absi(y - 1)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, 1.0 if d == 0 else (0.72 if d == 1 else 0.25)))
	return ImageTexture.create_from_image(img)


static func _make_beam_tex() -> ImageTexture:
	var img: Image = Image.create(26, 210, false, Image.FORMAT_RGBA8)
	for y: int in range(210):
		var v_fade: float = lerpf(0.08, 1.0, pow(float(y) / 209.0, 2.0))
		for x: int in range(26):
			var dx: float = absf((float(x) + 0.5) - 13.0) / 13.0
			var h_fade: float = pow(clampf(1.0 - dx, 0.0, 1.0), 2.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf((1.0 if dx < 0.20 else h_fade) * v_fade, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


static func _build_sub_ramp(eff: VfxPalette, stops: Array[float], alphas: Array[float]) -> GradientTexture1D:
	if eff == null or eff.color_ramp == null or eff.color_ramp.gradient == null:
		return null
	var grad: Gradient = Gradient.new()
	var n: int = mini(stops.size(), alphas.size())
	var offs: PackedFloat32Array = PackedFloat32Array()
	var cols: PackedColorArray = PackedColorArray()
	for i: int in range(n):
		var c: Color = eff.color_ramp.gradient.sample(clampf(stops[i], 0.0, 1.0))
		c.a = alphas[i]
		offs.append(float(i) / float(maxi(1, n - 1)))
		cols.append(c)
	grad.offsets = offs
	grad.colors = cols
	var tex: GradientTexture1D = GradientTexture1D.new()
	tex.width = 64
	tex.gradient = grad
	return tex


static func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t: float = clampf((x - edge0) / maxf(0.0001, edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
