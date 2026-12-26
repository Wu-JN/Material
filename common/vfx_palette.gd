class_name VfxPalette
extends Resource

## 数据驱动像素特效调色板与元素风格资源（供 Shader / PointLight2D / GPUParticles2D 统一注入）
## 约定：所有新建或重构的技能 Shader 禁止硬编码 RGB 色值，统一通过 apply_palette(palette) 注入。

const META_PPM_UNIQUE := &"_vfx_ppm_unique"
const META_MAT_UNIQUE := &"_vfx_mat_unique"

@export_group("Color & Light")
## 供 Shader 阶梯化上色（推荐 Gradient.GRADIENT_INTERPOLATE_CONSTANT 硬切换）
@export var color_ramp: GradientTexture1D
## 供主世界 PointLight2D 与 Shader/Add 发光层使用
@export var light_color: Color = Color(1.0, 0.72, 0.35, 1.0)
## 供主世界 PointLight2D.energy 与 Light 层 light_strength 使用
@export_range(0.0, 8.0, 0.05) var light_energy: float = 1.4
## 控制 Forward+ HDR 自发光倍率（如火焰高发光、水流低泛光）
@export_range(0.0, 6.0, 0.05) var glow_intensity: float = 1.6
## 供 GPUParticles2D 粒子生命周期颜色渐变（推荐 Constant 硬切换）
@export var particle_gradient: Gradient

@export_group("Elemental Feel (Optional)")
## 启用后覆写 ParticleProcessMaterial.gravity.y（负值上飘如火焰/烟雾，正值下落如水花/碎岩）
@export var override_particle_gravity: bool = false
@export var particle_gravity_y: float = 0.0
## 启用后覆写 Shader 的 noise_turbulence / turbulence uniform（轮廓噪声锐利度与翻滚幅度）
@export var override_noise_turbulence: bool = false
@export_range(0.0, 2.0, 0.05) var noise_turbulence: float = 0.35

var _cached_particle_tex: GradientTexture1D = null
var _cached_particle_src: Gradient = null
var _cached_snap_tex: ImageTexture = null
var _cached_snap_src: Gradient = null
var _cached_snap_count: int = 0


## 获取供 GPUParticles2D 使用的 1D 渐变纹理（自动缓存并在 particle_gradient 为空时回退 color_ramp）
func get_particle_ramp_texture() -> GradientTexture1D:
	if particle_gradient == null:
		return color_ramp
	if _cached_particle_tex == null or _cached_particle_src != particle_gradient:
		_cached_particle_src = particle_gradient
		_cached_particle_tex = GradientTexture1D.new()
		_cached_particle_tex.width = 128
		_cached_particle_tex.gradient = particle_gradient
	return _cached_particle_tex


## 返回 color_ramp 中的离散色阶数量（无色阶时返回 0）
func get_color_count() -> int:
	if color_ramp == null or color_ramp.gradient == null:
		return 0
	return color_ramp.gradient.colors.size()


## 生成供 pixel_dither.gdshader palette_tex 吸附使用的 1D ImageTexture
func get_snap_palette_texture() -> ImageTexture:
	if color_ramp == null or color_ramp.gradient == null:
		return null
	var grad: Gradient = color_ramp.gradient
	var cols: PackedColorArray = grad.colors
	if cols.is_empty():
		return null
	if _cached_snap_tex == null or _cached_snap_src != grad or _cached_snap_count != cols.size():
		_cached_snap_src = grad
		_cached_snap_count = cols.size()
		var img: Image = Image.create(cols.size(), 1, false, Image.FORMAT_RGBA8)
		for i in range(cols.size()):
			img.set_pixel(i, 0, cols[i])
		_cached_snap_tex = ImageTexture.create_from_image(img)
	return _cached_snap_tex


## 按 uniform 存在性安全注入到 ShaderMaterial（兼容自定义技能 Shader 与 common 标准材质）
func apply_to_shader(mat: ShaderMaterial) -> void:
	if mat == null or mat.shader == null:
		return
	var uniforms: Dictionary = {}
	for u_var in mat.shader.get_shader_uniform_list():
		var u: Dictionary = u_var as Dictionary
		uniforms[StringName(u["name"])] = true

	if color_ramp != null and uniforms.has(&"color_ramp"):
		mat.set_shader_parameter(&"color_ramp", color_ramp)

	var snap_tex: ImageTexture = get_snap_palette_texture()
	if snap_tex != null:
		if uniforms.has(&"palette_tex"):
			mat.set_shader_parameter(&"palette_tex", snap_tex)
		if uniforms.has(&"palette_size"):
			mat.set_shader_parameter(&"palette_size", get_color_count())

	if uniforms.has(&"hdr_scale"):
		mat.set_shader_parameter(&"hdr_scale", glow_intensity)
	if uniforms.has(&"glow_intensity"):
		mat.set_shader_parameter(&"glow_intensity", glow_intensity)
	if uniforms.has(&"light_color"):
		mat.set_shader_parameter(&"light_color", light_color)
	if uniforms.has(&"light_strength"):
		mat.set_shader_parameter(&"light_strength", light_energy)

	if override_noise_turbulence:
		if uniforms.has(&"noise_turbulence"):
			mat.set_shader_parameter(&"noise_turbulence", noise_turbulence)
		if uniforms.has(&"turbulence"):
			mat.set_shader_parameter(&"turbulence", noise_turbulence)


## 注入主世界 PointLight2D（空值安全，支持外部能量倍率）
func apply_to_light(light: PointLight2D, energy_scale: float = 1.0) -> void:
	if light == null:
		return
	light.color = light_color
	light.energy = light_energy * maxf(0.0, energy_scale)


## 注入 GPUParticles2D（自动独立拷贝共享材质，可选覆写 gravity.y，并同步关联的 ShaderMaterial）
func apply_to_particles(gp: GPUParticles2D) -> void:
	if gp == null:
		return
	if gp.process_material is ParticleProcessMaterial:
		var ppm: ParticleProcessMaterial = gp.process_material as ParticleProcessMaterial
		if not ppm.get_meta(META_PPM_UNIQUE, false):
			ppm = ppm.duplicate() as ParticleProcessMaterial
			ppm.set_meta(META_PPM_UNIQUE, true)
			gp.process_material = ppm
		var ramp_tex: GradientTexture1D = get_particle_ramp_texture()
		if ramp_tex != null:
			ppm.color_ramp = ramp_tex
		if override_particle_gravity:
			ppm.gravity = Vector3(ppm.gravity.x, particle_gravity_y, ppm.gravity.z)

	if gp.material is ShaderMaterial:
		var sm: ShaderMaterial = gp.material as ShaderMaterial
		if not sm.get_meta(META_MAT_UNIQUE, false):
			sm = sm.duplicate() as ShaderMaterial
			sm.set_meta(META_MAT_UNIQUE, true)
			gp.material = sm
		apply_to_shader(sm)
