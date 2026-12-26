class_name VFXPalettes
extends RefCounted

## 标准像素风色板库（暗 → 亮），支持动态换色、任意阶数重采样、
## Constant 硬切 Gradient 与支持 Forward+ HDR 权重的 1D ImageTexture 生成。

const PRESETS: Dictionary = {
	"fire": ["#1f0b10", "#4a1118", "#8c1d1c", "#cc3a1a", "#f2701f", "#ffae35", "#ffe27a", "#fff8d6"],
	"ember": ["#1a0a0e", "#3d1012", "#701a14", "#a8301a", "#e0561e", "#ff8a2a", "#ffc46a"],
	"lava": ["#14060a", "#380a10", "#6e1210", "#ac2410", "#e8501a", "#ff8c2a", "#ffd25a"],
	"smoke": ["#0e0c12", "#1d1a22", "#2e2a35", "#433e4b", "#5c5664", "#7b7484", "#a39cab"],
	"dust": ["#1c1610", "#33281c", "#4f3f2c", "#6e5a40", "#927a58", "#b89f78", "#dcc8a2"],
	"ice": ["#0c1430", "#162c5c", "#1f4f94", "#2f7fcc", "#58b4ec", "#9bdcff", "#d8f4ff", "#ffffff"],
	"water": ["#081830", "#0e2e5a", "#14508c", "#1c76bc", "#36a2e0", "#78ccf4", "#c4ecff", "#ffffff"],
	"electric": ["#0a0f2e", "#172a78", "#2550d0", "#3f8cff", "#7cc8ff", "#c8f0ff", "#ffffff"],
	"volt": ["#24160a", "#5e3a0c", "#a8680f", "#e8a218", "#ffd23c", "#fff08a", "#ffffff"],
	"poison": ["#0d1a0c", "#173a14", "#265e18", "#3f8a1e", "#6cb82a", "#a8e04a", "#e0ff8a"],
	"holy": ["#2a1c08", "#5a3e10", "#9a6c18", "#d8a428", "#ffd84a", "#fff09a", "#fffbe6", "#ffffff"],
	"heal": ["#08201a", "#0f3f2c", "#17663e", "#24924e", "#3ec466", "#7ee88a", "#c8ffc4", "#ffffff"],
	"arcane": ["#140a26", "#2b1252", "#481c88", "#6b2cc0", "#9a48ec", "#c684ff", "#ecc8ff", "#ffffff"],
	"shadow": ["#050308", "#0f0a18", "#1c1230", "#2c1a4a", "#432468", "#5e3290", "#8048b8", "#a970e0"],
	"blood": ["#14040a", "#3a0a14", "#6a101c", "#a01824", "#d42a30", "#ff5a50", "#ff9a8a"],
	"earth": ["#140e0a", "#2a1e14", "#47321e", "#69492a", "#8e6638", "#b88a52", "#dcb47c"],
	"stone": ["#0e0e12", "#1c1c24", "#2c2c38", "#42424f", "#5c5c6b", "#7d7d8c", "#a4a4b2", "#d0d0da"],
	"gold": ["#1e1206", "#4a2c08", "#86520c", "#c48412", "#f0b424", "#ffe066", "#fff6c4", "#ffffff"],
	"leaf": ["#0c1a0e", "#163418", "#225224", "#357530", "#4f9a3a", "#7cc048", "#b4e070", "#e4ffb0"],
	"metal": ["#0c0e14", "#1c2230", "#2e3648", "#4a5468", "#6e7a90", "#9aa6ba", "#d0d8e6", "#ffffff"],
	"neon": ["#1a0516", "#3d0a33", "#701560", "#b0228f", "#f53cd1", "#ff86e6", "#ffd2f6", "#ffffff"],
	"cyber": ["#041418", "#08303a", "#0c5260", "#108088", "#18b4b0", "#4ce8d8", "#b4fff0", "#ffffff"],
}


## 是否存在指定名称的内置色板
static func has_preset(preset_name: String) -> bool:
	return PRESETS.has(preset_name)


## 获取内置色板（暗 → 亮）；未找到时返回空数组
static func get_preset(preset_name: String) -> PackedColorArray:
	var out: PackedColorArray = PackedColorArray()
	if not PRESETS.has(preset_name):
		return out
	var hex_list: Array = PRESETS[preset_name] as Array
	for item in hex_list:
		out.append(Color(String(item)))
	return out


## 获取全部内置色板名称列表
static func get_preset_names() -> PackedStringArray:
	var names: PackedStringArray = PackedStringArray()
	for k in PRESETS.keys():
		names.append(String(k))
	names.sort()
	return names


## 将任意长度色板重采样为 count 个色阶（保证端点保留）
static func fit(ramp: PackedColorArray, count: int) -> PackedColorArray:
	var out: PackedColorArray = PackedColorArray()
	if count <= 0 or ramp.is_empty():
		return out
	if ramp.size() == 1:
		for _i in range(count):
			out.append(ramp[0])
		return out
	if count == 1:
		out.append(ramp[ramp.size() - 1])
		return out
	var last_idx: int = ramp.size() - 1
	for i in range(count):
		var u: float = float(i) / float(count - 1)
		var src_idx: int = clampi(int(roundf(u * float(last_idx))), 0, last_idx)
		out.append(ramp[src_idx])
	return out


## 构建像素风 Constant 硬切换 Gradient（可选翻转方向与 alpha 节点）
static func to_gradient(
	ramp: PackedColorArray,
	reverse: bool = false,
	alpha_stops: PackedFloat32Array = PackedFloat32Array()
) -> Gradient:
	var g: Gradient = Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	if ramp.is_empty():
		return g
	var n: int = ramp.size()
	var offs: PackedFloat32Array = PackedFloat32Array()
	var cols: PackedColorArray = PackedColorArray()
	for i in range(n):
		var src_idx: int = (n - 1 - i) if reverse else i
		var c: Color = ramp[src_idx]
		if not alpha_stops.is_empty():
			var a_idx: int = clampi(int(roundf(float(i) / float(maxi(1, n - 1)) * float(alpha_stops.size() - 1))), 0, alpha_stops.size() - 1)
			c.a = alpha_stops[a_idx]
		offs.append(float(i) / float(n))
		cols.append(c)
	g.offsets = offs
	g.colors = cols
	return g


## 构建 1D 色表纹理（任意 hdr_weight > 1.0 时自动升级为 RGBAF 保留 Forward+ HDR 亮度）
static func to_ramp_texture(
	ramp: PackedColorArray,
	reverse: bool = false,
	hdr_weights: PackedFloat32Array = PackedFloat32Array()
) -> ImageTexture:
	if ramp.is_empty():
		return null
	var use_hdr: bool = false
	for w in hdr_weights:
		if w > 1.0:
			use_hdr = true
			break
	var n: int = ramp.size()
	var fmt: Image.Format = Image.FORMAT_RGBAF if use_hdr else Image.FORMAT_RGBA8
	var img: Image = Image.create(n, 1, false, fmt)
	for i in range(n):
		var src_idx: int = (n - 1 - i) if reverse else i
		var c: Color = ramp[src_idx]
		if not hdr_weights.is_empty():
			var w: float = hdr_weights[mini(i, hdr_weights.size() - 1)]
			c = Color(c.r * w, c.g * w, c.b * w, c.a)
		img.set_pixel(i, 0, c)
	return ImageTexture.create_from_image(img)


## 按标准出池参数优先级解析色板：params["palette"] > params["palette_preset"] > fallback_preset
static func resolve_from_params(params: Dictionary, fallback_preset: String = "fire") -> PackedColorArray:
	if params.has("palette"):
		var raw: Variant = params["palette"]
		if raw is PackedColorArray:
			var arr: PackedColorArray = raw as PackedColorArray
			if not arr.is_empty():
				return arr
		elif raw is Array:
			var list: Array = raw as Array
			var parsed: PackedColorArray = PackedColorArray()
			for item in list:
				if item is Color:
					parsed.append(item as Color)
				elif item is String:
					parsed.append(Color(item as String))
			if not parsed.is_empty():
				return parsed
	if params.has("palette_preset"):
		var preset_name: String = String(params["palette_preset"])
		if has_preset(preset_name):
			return get_preset(preset_name)
	return get_preset(fallback_preset)


## 将色板写入 ShaderMaterial（适配 common/pixel_dither.gdshader 等标准材质）
static func apply_palette_to_material(
	mat: ShaderMaterial,
	ramp: PackedColorArray,
	hdr_weights: PackedFloat32Array = PackedFloat32Array(),
	tex_param: StringName = &"palette_tex",
	size_param: StringName = &"palette_size"
) -> ImageTexture:
	if mat == null:
		return null
	if ramp.is_empty():
		mat.set_shader_parameter(size_param, 0)
		return null
	var tex: ImageTexture = to_ramp_texture(ramp, false, hdr_weights)
	mat.set_shader_parameter(tex_param, tex)
	mat.set_shader_parameter(size_param, ramp.size())
	return tex


## 桥接工厂：将内置预设一键构建为可注入的 VfxPalette 资源
static func to_vfx_palette(
	preset_name: String,
	light_energy: float = 1.4,
	glow_intensity: float = 1.6,
	override_gravity: bool = false,
	gravity_y: float = 0.0,
	override_turbulence: bool = false,
	turbulence: float = 0.35
) -> VfxPalette:
	var ramp: PackedColorArray = get_preset(preset_name)
	if ramp.is_empty():
		return null
	var pal: VfxPalette = VfxPalette.new()
	var ramp_grad: Gradient = to_gradient(ramp, false)
	var ramp_tex: GradientTexture1D = GradientTexture1D.new()
	ramp_tex.width = 64
	ramp_tex.gradient = ramp_grad
	pal.color_ramp = ramp_tex
	pal.particle_gradient = to_gradient(ramp, true)
	var light_idx: int = clampi(int(roundf(float(ramp.size() - 1) * 0.72)), 0, ramp.size() - 1)
	pal.light_color = ramp[light_idx]
	pal.light_energy = light_energy
	pal.glow_intensity = glow_intensity
	pal.override_particle_gravity = override_gravity
	pal.particle_gravity_y = gravity_y
	pal.override_noise_turbulence = override_turbulence
	pal.noise_turbulence = turbulence
	return pal
