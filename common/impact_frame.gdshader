shader_type canvas_item;

// 全屏二值化黑白高对比度冲击帧 Shader（挂在主视口顶层 CanvasLayer 的 ColorRect 上）
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;
uniform vec2 center_uv = vec2(0.5, 0.5);
uniform vec2 screen_res = vec2(480.0, 270.0);
uniform float threshold : hint_range(0.0, 1.0) = 0.36;
uniform float line_strength : hint_range(0.0, 1.0) = 0.42;
uniform bool invert_colors = false;


float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}


void fragment() {
	vec2 safe_res = max(screen_res, vec2(1.0));
	vec2 snapped_uv = (floor(SCREEN_UV * safe_res) + 0.5) / safe_res;
	vec3 screen_col = texture(screen_texture, snapped_uv).rgb;
	float luma = dot(screen_col, vec3(0.299, 0.587, 0.114));

	float aspect = safe_res.x / safe_res.y;
	vec2 rel = snapped_uv - center_uv;
	rel.x *= aspect;
	float dist = length(rel);
	float angle = atan(rel.y, rel.x);

	// 番剧集中线：以屏幕投影中心汇聚的硬朗放射锐线
	float ray_count = 72.0;
	float sector = floor((angle + PI) / TAU * ray_count);
	float ray_rand = hash11(sector * 13.73 + 5.1);
	float ray_phase = abs(fract((angle + PI) / TAU * ray_count) - 0.5);
	float ray_width = mix(0.08, 0.24, ray_rand);
	float ray_mask = step(ray_phase, ray_width) * step(0.45, ray_rand);
	float radial_window = step(0.14 + ray_rand * 0.16, dist);
	float focus_lines = ray_mask * radial_window * line_strength;

	// 中心极亮高光区强制偏白，强化爆点聚焦感
	float core_punch = step(dist, 0.085) * 0.65;
	float combined = luma + core_punch - focus_lines * 0.72;
	float binary = step(threshold, combined);

	// 极性反转支持：2~3 帧内黑白交替闪烁
	if (invert_colors) {
		binary = 1.0 - binary;
	}

	vec3 dark_col = vec3(0.02, 0.01, 0.03);
	vec3 light_col = vec3(1.0, 1.0, 0.98);
	COLOR = vec4(mix(dark_col, light_col, binary), 1.0);
}
