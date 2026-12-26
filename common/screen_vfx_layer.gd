class_name ScreenVFXLayer
extends CanvasLayer

## 通用主视口全屏后处理叠加层（冲击帧 / 全屏白闪 / 径向空气折射波）
## 必须挂载在主视口下（不可放入 PixelVFXLayer 离屏 SubViewport），
## 以便 hint_screen_texture 捕获 Layer 0 主世界与 Layer 1 特效层合成后的完整画面。

@export var default_screen_resolution: Vector2 = Vector2(480.0, 270.0)
@export var latch_two_frame_impact: bool = true

@onready var shockwave_rect: ColorRect = $ShockwaveRect
@onready var white_flash_rect: ColorRect = $WhiteFlashRect
@onready var impact_frame_rect: ColorRect = $ImpactFrameRect

var _shockwave_mat: ShaderMaterial = null
var _impact_mat: ShaderMaterial = null

var _impact_active: bool = false
var _impact_session_flipped: bool = false
var _flash_active: bool = false
var _shockwave_active: bool = false

var _world_center: Vector2 = Vector2.ZERO

var _flash_elapsed: float = 0.0
var _flash_duration: float = 0.20
var _flash_peak_alpha: float = 0.95
var _flash_color: Color = Color(1.0, 0.98, 0.92, 1.0)

var _shockwave_elapsed: float = 0.0
var _shockwave_duration: float = 0.55
var _shockwave_max_radius: float = 1.35
var _shockwave_strength: float = 0.045


func _ready() -> void:
	if shockwave_rect.material is ShaderMaterial:
		_shockwave_mat = shockwave_rect.material.duplicate() as ShaderMaterial
		shockwave_rect.material = _shockwave_mat
	if impact_frame_rect.material is ShaderMaterial:
		_impact_mat = impact_frame_rect.material.duplicate() as ShaderMaterial
		impact_frame_rect.material = _impact_mat

	shockwave_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	impact_frame_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	shockwave_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	white_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	impact_frame_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

	reset_immediate()


func _exit_tree() -> void:
	reset_immediate()


func _process(delta: float) -> void:
	if not _impact_active and not _flash_active and not _shockwave_active:
		if visible:
			visible = false
		return

	var screen_uv: Vector2 = _project_world_to_uv(_world_center)
	var vp_res: Vector2 = _get_screen_resolution()

	if _impact_active and _impact_mat != null:
		_impact_mat.set_shader_parameter(&"center_uv", screen_uv)
		_impact_mat.set_shader_parameter(&"screen_res", vp_res)

	if _flash_active:
		_flash_elapsed += delta
		var t: float = clampf(_flash_elapsed / maxf(_flash_duration, 0.001), 0.0, 1.0)
		var alpha: float = _flash_peak_alpha * (1.0 - t) * (1.0 - t)
		white_flash_rect.color = Color(_flash_color.r, _flash_color.g, _flash_color.b, alpha)
		if t >= 1.0:
			_flash_active = false
			white_flash_rect.visible = false
			white_flash_rect.color = Color(_flash_color.r, _flash_color.g, _flash_color.b, 0.0)

	if _shockwave_active and _shockwave_mat != null:
		_shockwave_elapsed += delta
		var t: float = clampf(_shockwave_elapsed / maxf(_shockwave_duration, 0.001), 0.0, 1.0)
		var eased: float = 1.0 - pow(1.0 - t, 2.2)
		var radius: float = eased * _shockwave_max_radius
		var strength: float = _shockwave_strength * (1.0 - t)
		_shockwave_mat.set_shader_parameter(&"center_uv", screen_uv)
		_shockwave_mat.set_shader_parameter(&"screen_res", vp_res)
		_shockwave_mat.set_shader_parameter(&"ring_radius", radius)
		_shockwave_mat.set_shader_parameter(&"refraction_strength", strength)
		if t >= 1.0:
			_shockwave_active = false
			shockwave_rect.visible = false
			_shockwave_mat.set_shader_parameter(&"refraction_strength", 0.0)

	if not _impact_active and not _flash_active and not _shockwave_active:
		visible = false


## 开关全屏二值化黑白冲击帧（支持极性反转）
func set_impact_frame(
	active: bool,
	world_center: Vector2 = Vector2.ZERO,
	invert_colors: bool = false,
	threshold: float = 0.36,
	line_strength: float = 0.42
) -> void:
	var was_active: bool = _impact_active
	_impact_active = active
	impact_frame_rect.visible = active
	if active:
		var effective_invert: bool = invert_colors
		if not was_active:
			_impact_session_flipped = invert_colors
		elif invert_colors:
			_impact_session_flipped = true
		elif latch_two_frame_impact and _impact_session_flipped:
			effective_invert = true
		_world_center = world_center
		if _impact_mat != null:
			_impact_mat.set_shader_parameter(&"center_uv", _project_world_to_uv(_world_center))
			_impact_mat.set_shader_parameter(&"screen_res", _get_screen_resolution())
			_impact_mat.set_shader_parameter(&"invert_colors", effective_invert)
			_impact_mat.set_shader_parameter(&"threshold", threshold)
			_impact_mat.set_shader_parameter(&"line_strength", line_strength)
		visible = true
	else:
		_impact_session_flipped = false
		if not _flash_active and not _shockwave_active:
			visible = false


## 触发全屏白闪（纯浮点倒计时衰减，无 await）
func trigger_white_flash(
	peak_alpha: float = 0.95,
	fade_duration: float = 0.20,
	flash_color: Color = Color(1.0, 0.98, 0.92, 1.0)
) -> void:
	_flash_active = true
	_flash_elapsed = 0.0
	_flash_duration = maxf(fade_duration, 0.01)
	_flash_peak_alpha = clampf(peak_alpha, 0.0, 1.0)
	_flash_color = flash_color
	white_flash_rect.color = Color(_flash_color.r, _flash_color.g, _flash_color.b, _flash_peak_alpha)
	white_flash_rect.visible = true
	visible = true


## 触发屏幕空间径向空气折射波
func trigger_shockwave(
	world_center: Vector2,
	duration: float = 0.55,
	max_radius: float = 1.35,
	strength: float = 0.045
) -> void:
	_world_center = world_center
	_shockwave_active = true
	_shockwave_elapsed = 0.0
	_shockwave_duration = maxf(duration, 0.01)
	_shockwave_max_radius = maxf(max_radius, 0.05)
	_shockwave_strength = maxf(strength, 0.0)
	if _shockwave_mat != null:
		_shockwave_mat.set_shader_parameter(&"center_uv", _project_world_to_uv(_world_center))
		_shockwave_mat.set_shader_parameter(&"screen_res", _get_screen_resolution())
		_shockwave_mat.set_shader_parameter(&"ring_radius", 0.0)
		_shockwave_mat.set_shader_parameter(&"refraction_strength", _shockwave_strength)
	shockwave_rect.visible = true
	visible = true


## 立即复位全部全屏遮罩（兜底防黑屏/黑白画面卡死）
func reset_immediate() -> void:
	_impact_active = false
	_impact_session_flipped = false
	_flash_active = false
	_shockwave_active = false
	_flash_elapsed = 0.0
	_shockwave_elapsed = 0.0

	if is_instance_valid(shockwave_rect):
		shockwave_rect.visible = false
	if is_instance_valid(white_flash_rect):
		white_flash_rect.visible = false
		white_flash_rect.color = Color(1.0, 0.98, 0.92, 0.0)
	if is_instance_valid(impact_frame_rect):
		impact_frame_rect.visible = false

	if _shockwave_mat != null:
		_shockwave_mat.set_shader_parameter(&"ring_radius", 0.0)
		_shockwave_mat.set_shader_parameter(&"refraction_strength", 0.0)
	if _impact_mat != null:
		_impact_mat.set_shader_parameter(&"invert_colors", false)

	visible = false


func _project_world_to_uv(world_pos: Vector2) -> Vector2:
	var vp: Viewport = get_viewport()
	if vp == null:
		return Vector2(0.5, 0.5)
	var vp_size: Vector2 = vp.get_visible_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		return Vector2(0.5, 0.5)
	var screen_pos: Vector2 = vp.get_canvas_transform() * world_pos
	return screen_pos / vp_size


func _get_screen_resolution() -> Vector2:
	var vp: Viewport = get_viewport()
	if vp == null:
		return default_screen_resolution
	var vp_size: Vector2 = vp.get_visible_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		return default_screen_resolution
	return vp_size
