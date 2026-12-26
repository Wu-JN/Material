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


float radial_wedge_layer(float norm_a, float dist, float ray_count, float seed, float width_min, float width_max, float keep_prob, float start_min, float start_span) {
	float scaled = norm_a * ray_count;
	float sector = floor(scaled);
	float rnd_a = hash11(sector * 13.73 + seed);
	float rnd_b = hash11(sector * 29.17 + seed + 4.3);
	float jitter = (rnd_b - 0.5) * 0.28;
	float phase = abs(fract(scaled + jitter) - 0.5);
	// 离中心越远楔形越粗，尖端向爆心汇聚收尖（全程硬 step 边缘）
	float taper = clamp((dist - start_min) * 1.45, 0.08, 1.0);
	float half_w = mix(width_min, width_max, rnd_a) * taper;
	float start_r = start_min + rnd_b * start_span;
	return step(phase, half_w) * step(keep_prob, rnd_a) * step(start_r, dist);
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
	float norm_a = (angle + PI) / TAU;

	// 第 1 帧与第 2 帧切换种子，保持轻微闪动但不全屏涂死纯黑/纯白
	float frame_seed = invert_colors ? 29.3 : 5.7;
	float rays_on = step(0.01, line_strength);

	// 稀疏极细的外围放射集中线（宽度收窄、仅出现在屏幕外围，保留原场景可读性）
	float outer_ray = radial_wedge_layer(norm_a, dist, 56.0, frame_seed, 0.014, 0.038, 0.74, 0.34, 0.16) * rays_on;
	float fine_accent = radial_wedge_layer(norm_a, dist, 88.0, frame_seed + 13.7, 0.010, 0.024, 0.82, 0.38, 0.18) * rays_on;

	if (!invert_colors) {
		// 第 1 帧：压暗原场景保留轮廓 + 稀疏淡暖白/暗绯红外围细线 + 克制爆心小星芒
		float hi = step(max(threshold + 0.24, 0.56), luma);
		vec3 base_col = screen_col * 0.48 + vec3(0.24, 0.21, 0.19) * hi;

		vec3 pale_line = vec3(0.90, 0.86, 0.78);
		vec3 dull_red = vec3(0.82, 0.20, 0.18);
		float sec_idx = floor(norm_a * 56.0);
		float is_red = step(0.68, hash11(sec_idx * 7.13 + frame_seed));

		base_col = mix(base_col, pale_line, max(outer_ray * (1.0 - is_red), fine_accent));
		base_col = mix(base_col, dull_red, outer_ray * is_red);

		// 克制的小型爆心硬边星芒核与短十字臂
		float core_disc = step(dist, 0.042);
		float cross_h = step(abs(rel.y), 0.008) * step(abs(rel.x), 0.13);
		float cross_v = step(abs(rel.x), 0.008) * step(abs(rel.y), 0.13);
		base_col = mix(base_col, pale_line, max(core_disc, max(cross_h, cross_v)));
		COLOR = vec4(base_col, 1.0);
	} else {
		// 第 2 帧：去掉刺眼纯白反色与大黑洞，改为短促深对比暗调底 + 极细外围暗线 + 小收缩暗核
		float hi = step(max(threshold + 0.18, 0.50), luma);
		vec3 base_col = screen_col * 0.32 + vec3(0.32, 0.29, 0.26) * hi;

		vec3 dark_line = vec3(0.05, 0.03, 0.06);
		vec3 thin_ring_col = vec3(0.94, 0.92, 0.86);
		float dark_rays = radial_wedge_layer(norm_a, dist, 64.0, frame_seed + 4.1, 0.012, 0.032, 0.76, 0.38, 0.18) * rays_on;
		base_col = mix(base_col, dark_line, dark_rays);

		// 极小收缩暗核 + 1px 级别亮白细环，轻盈衔接引爆白闪
		float inner_ring = step(abs(dist - 0.046), 0.007);
		float tiny_core = step(dist, 0.036);
		base_col = mix(base_col, thin_ring_col, inner_ring);
		base_col = mix(base_col, dark_line, tiny_core);
		COLOR = vec4(base_col, 1.0);
	}
}
