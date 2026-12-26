class_name HitSparkVFX
extends GPUParticles2D

## 通用一次性像素粒子特效模板（可直接接入 VFXPool 对象池）
## 使用方式：将本脚本挂到 One-Shot 的 GPUParticles2D 场景根节点，
## 通过 VFXPool.spawn_visual(scene, world_pos, rot) 调用即可自动播放并回收。
signal pool_finished(node: Node)

## 粒子生命周期结束后额外预留的回收缓冲时长（秒）
@export var extra_tail_margin: float = 0.05
## 默认调色板资源（为空时保留场景原本的材质与粒子参数）
@export var default_palette: VfxPalette = null

const _MANAGED_SHADER_UNIFORMS: Array[StringName] = [
	&"color_ramp",
	&"palette_tex",
	&"palette_size",
	&"hdr_scale",
	&"glow_intensity",
	&"light_strength",
	&"light_color",
	&"noise_turbulence",
	&"turbulence",
]

var _recycle_timer: float = 0.0
var _active: bool = false
var _base_speed_scale: float = 1.0
var _shader_mat: ShaderMaterial = null
var _ppm: ParticleProcessMaterial = null
var _default_color_ramp: Texture2D = null
var _default_gravity: Vector3 = Vector3.ZERO
var _default_shader_params: Dictionary = {}
var _palette_tex: ImageTexture = null


func _ready() -> void:
	_base_speed_scale = speed_scale
	if process_material is ParticleProcessMaterial:
		_ppm = process_material.duplicate() as ParticleProcessMaterial
		_ppm.set_meta(VfxPalette.META_PPM_UNIQUE, true)
		process_material = _ppm
		_default_color_ramp = _ppm.color_ramp
		_default_gravity = _ppm.gravity
	if material is ShaderMaterial:
		_shader_mat = material.duplicate() as ShaderMaterial
		_shader_mat.set_meta(VfxPalette.META_MAT_UNIQUE, true)
		material = _shader_mat
		_capture_default_shader_params()
	if default_palette != null:
		apply_palette(default_palette)


## 标准换肤入口（null 安全：未传入时回退 default_palette 或场景初始默认表现）
func apply_palette(palette: VfxPalette) -> void:
	_restore_defaults()
	var effective: VfxPalette = palette if palette != null else default_palette
	if effective != null:
		effective.apply_to_particles(self)


func activate_from_pool(data: Dictionary) -> void:
	# 1. 先归位与重置缩放/镜像/倍速，避免 world-space 粒子从旧位置拉丝
	if data.has("position"):
		global_position = data["position"] as Vector2
	if data.has("rotation"):
		rotation = float(data["rotation"])
	var flip_x: bool = bool(data["flip"]) if data.has("flip") else false
	scale = Vector2(-1.0 if flip_x else 1.0, 1.0)
	var mult_speed: float = maxf(float(data["speed_scale"]), 0.001) if data.has("speed_scale") else 1.0
	speed_scale = _base_speed_scale * mult_speed

	# 2. 按标准出池参数锁定确定性种子与调色板（兼容 VfxPalette / PackedColorArray / palette_preset）
	if data.has("seed") or data.has("take"):
		use_fixed_seed = true
		seed = VFXSeed.resolve_seed(data, maxi(1, seed))
	var has_pal_key: bool = data.has("palette")
	if has_pal_key and data["palette"] is VfxPalette:
		apply_palette(data["palette"] as VfxPalette)
	elif (has_pal_key and data["palette"] != null) or data.has("palette_preset"):
		_restore_defaults()
		if _shader_mat != null:
			var ramp: PackedColorArray = VFXPalettes.resolve_from_params(data)
			_palette_tex = VFXPalettes.apply_palette_to_material(_shader_mat, ramp)
	else:
		apply_palette(null)
	if _shader_mat != null and data.has("light_scale"):
		var ls: float = float(data["light_scale"])
		if _default_shader_params.has(&"light_strength"):
			_shader_mat.set_shader_parameter(&"light_strength", ls)

	# 3. 恢复可见性与节点运行
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT

	# 4. 强制重置粒子缓冲并在新位置发射
	one_shot = true
	restart()
	emitting = true

	# 5. 使用浮点倒计时等待播放完毕，避免 await create_timer 协程悬空
	var safe_speed: float = maxf(speed_scale, 0.001)
	_recycle_timer = (lifetime / safe_speed) + extra_tail_margin
	_active = true


func deactivate_to_pool() -> void:
	_active = false
	_recycle_timer = 0.0
	speed_scale = _base_speed_scale
	emitting = false
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED


func _process(delta: float) -> void:
	if not _active:
		return
	_recycle_timer -= delta
	if _recycle_timer <= 0.0:
		_active = false
		pool_finished.emit(self)


func _capture_default_shader_params() -> void:
	_default_shader_params.clear()
	if _shader_mat == null or _shader_mat.shader == null:
		return
	var present: Dictionary = {}
	for u_var in _shader_mat.shader.get_shader_uniform_list():
		var u: Dictionary = u_var as Dictionary
		present[StringName(u["name"])] = true
	for key in _MANAGED_SHADER_UNIFORMS:
		if present.has(key):
			_default_shader_params[key] = _shader_mat.get_shader_parameter(key)


func _restore_defaults() -> void:
	_palette_tex = null
	if _ppm != null:
		_ppm.color_ramp = _default_color_ramp
		_ppm.gravity = _default_gravity
	if _shader_mat != null:
		for key_var in _default_shader_params:
			var key: StringName = key_var as StringName
			_shader_mat.set_shader_parameter(key, _default_shader_params[key_var])
