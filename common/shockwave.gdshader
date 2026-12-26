shader_type canvas_item;

// 屏幕空间像素对齐径向空气折射波 Shader（挂在主视口顶层 CanvasLayer 的 ColorRect 上）
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;
uniform vec2 center_uv = vec2(0.5, 0.5);
uniform vec2 screen_res = vec2(480.0, 270.0);
uniform float ring_radius : hint_range(0.0, 2.5) = 0.0;
uniform float band_width : hint_range(0.01, 0.4) = 0.11;
uniform float refraction_strength : hint_range(0.0, 0.2) = 0.045;
uniform float chromatic_shift : hint_range(0.0, 4.0) = 1.0;
uniform float rim_boost : hint_range(0.0, 1.0) = 0.35;


void fragment() {
	vec2 safe_res = max(screen_res, vec2(1.0));
	float aspect = safe_res.x / safe_res.y;
	vec2 snapped_uv = (floor(SCREEN_UV * safe_res) + 0.5) / safe_res;

	vec2 rel = snapped_uv - center_uv;
	rel.x *= aspect;
	float dist = length(rel);
	float delta_r = dist - ring_radius;

	// 环带外直接硬裁剪，避免无意义采样与性能开销
	if (abs(delta_r) > band_width || dist < 0.0001 || refraction_strength <= 0.0001) {
		discard;
	}

	float norm_t = delta_r / band_width; // -1..1
	float wave = cos(norm_t * PI * 0.5);
	float stepped_wave = floor(wave * 4.0) / 4.0;
	vec2 dir = vec2(rel.x / aspect, rel.y) / dist;

	// 偏移量对齐整数像素网格，防止产生双线性模糊
	vec2 raw_offset = dir * (norm_t * stepped_wave * refraction_strength);
	vec2 pixel_offset = floor(raw_offset * safe_res + 0.5) / safe_res;
	vec2 base_uv = clamp(snapped_uv + pixel_offset, vec2(0.0), vec2(1.0));

	vec2 chroma_step = floor(dir * chromatic_shift + 0.5) / safe_res;
	float r_ch = texture(screen_texture, clamp(base_uv + chroma_step, vec2(0.0), vec2(1.0))).r;
	float g_ch = texture(screen_texture, base_uv).g;
	float b_ch = texture(screen_texture, clamp(base_uv - chroma_step, vec2(0.0), vec2(1.0))).b;

	// 极薄的波峰亮边增强气浪可读性
	float rim_mask = step(abs(norm_t), 0.22);
	vec3 rim_col = vec3(1.0, 0.96, 0.86) * (rim_mask * rim_boost * stepped_wave);
	COLOR = vec4(vec3(r_ch, g_ch, b_ch) + rim_col, 1.0);
}
