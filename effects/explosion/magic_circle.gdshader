shader_type canvas_item;

// 极坐标程序化像素风魔法阵 / 地面冲击波环 / 奇点星芒 Shader
// pattern_mode: 0 = 魔法阵, 1 = 地面冲击波气浪环, 2 = 纯白奇点星芒
uniform int pattern_mode : hint_range(0, 2) = 0;
uniform float pixel_res : hint_range(16.0, 256.0) = 128.0;
uniform float anim_time = 0.0;
uniform float unfurl_progress : hint_range(0.0, 1.0) = 1.0;
uniform float collapse_progress : hint_range(0.0, 1.0) = 0.0;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;

uniform float ring_radius : hint_range(0.0, 1.0) = 0.45;
uniform float ring_width : hint_range(0.01, 0.35) = 0.09;
uniform int tick_count : hint_range(4, 64) = 24;
uniform int polygon_sides : hint_range(3, 12) = 6;
uniform float pulse_speed = 5.0;
uniform float hdr_boost : hint_range(0.5, 4.0) = 1.8;

uniform vec3 color_outer = vec3(1.15, 0.14, 0.08);
uniform vec3 color_inner = vec3(1.35, 0.68, 0.12);
uniform vec3 color_hot = vec3(1.5, 1.35, 0.85);

// 扩展位：开启后可用外部黑白像素贴图替代程序化魔法阵图形，同时保留全部 HDR 脉冲/坍缩/消散逻辑
uniform bool use_custom_mask = false;
uniform sampler2D custom_mask_tex : filter_nearest, repeat_disable, hint_default_white;


float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}


// 正多边形径向距离比（用于硬朗内接几何星纹）
float polygon_sdf(vec2 p, float radius, int sides, float rot) {
	float angle = atan(p.y, p.x) + rot;
	float sector = TAU / float(max(sides, 3));
	float d = cos(floor(0.5 + angle / sector) * sector - angle) * length(p);
	return d - radius;
}


float band_mask(float dist, float target, float half_w) {
	return step(abs(dist - target), half_w);
}


void fragment() {
	float res = max(pixel_res, 16.0);
	vec2 snapped_uv = (floor(UV * res) + 0.5) / res;
	vec2 p = snapped_uv * 2.0 - 1.0;
	float r = length(p);
	float angle = atan(p.y, p.x);

	if (dissolve_progress >= 0.999) {
		discard;
	}

	// 模式 2：中心极小超亮纯白奇点星芒
	if (pattern_mode == 2) {
		float pulse = 0.88 + 0.12 * sin(anim_time * 38.0);
		float core = step(r, 0.24 * pulse);
		float cross_h = step(abs(p.y), 0.065) * step(abs(p.x), 0.92 * pulse);
		float cross_v = step(abs(p.x), 0.065) * step(abs(p.y), 0.92 * pulse);
		float diamond = step(abs(p.x) + abs(p.y), 0.42 * pulse);
		float mask = max(max(core, diamond), max(cross_h, cross_v));
		if (mask < 0.5) {
			discard;
		}
		vec3 col = mix(color_inner * 1.4, vec3(2.8, 2.75, 2.55), max(core, step(abs(p.x) + abs(p.y), 0.22)));
		COLOR = vec4(col * hdr_boost * 0.85, 1.0);
	} else if (pattern_mode == 1) {
		// 模式 1：地面高速扩散椭圆冲击波气浪环
		float noise = hash21(vec2(floor((angle + PI) / TAU * 48.0), floor(ring_radius * 24.0)));
		float jitter = (noise - 0.5) * 0.045;
		float lead_band = band_mask(r + jitter, ring_radius, ring_width * 0.55);
		float trail_band = band_mask(r - jitter * 0.6, max(ring_radius - ring_width * 1.15, 0.0), ring_width * 0.36);

		// 噪声缺口与消散侵蚀
		float notch = step(dissolve_progress * 0.95, hash21(floor(snapped_uv * res * 0.5)) * 0.85 + 0.15);
		float alpha_mask = max(lead_band, trail_band) * notch;
		if (alpha_mask < 0.5 || r > 0.99) {
			discard;
		}

		vec3 wave_col = trail_band > 0.5 ? color_outer : mix(color_inner, color_hot, step(abs(r + jitter - ring_radius), ring_width * 0.25));
		COLOR = vec4(wave_col * hdr_boost, 1.0);
	} else {
		// 模式 0：多层极坐标程序化魔法阵
		float collapse_scale = max(1.0 - collapse_progress * 0.84, 0.16);
		vec2 cp = p / collapse_scale;
		float cr = length(cp);
		float ca = atan(cp.y, cp.x);
		float norm_a = (ca + PI) / TAU;

		if (cr > 0.98) {
			discard;
		}

		float draw_mask = 0.0;
		float hot_mask = 0.0;

		if (use_custom_mask) {
			vec2 mask_uv = cp * 0.5 + 0.5;
			if (mask_uv.x < 0.0 || mask_uv.x > 1.0 || mask_uv.y < 0.0 || mask_uv.y > 1.0) {
				discard;
			}
			float tex_luma = dot(texture(custom_mask_tex, mask_uv).rgb, vec3(0.299, 0.587, 0.114));
			float tex_alpha = texture(custom_mask_tex, mask_uv).a;
			draw_mask = step(0.45, tex_luma * tex_alpha);
			hot_mask = step(0.78, tex_luma * tex_alpha);
		} else {
			// 外圈双同心硬环 + 中内环
			float ring_outer = band_mask(cr, 0.91, 0.028);
			float ring_sub = band_mask(cr, 0.80, 0.018);
			float ring_mid = band_mask(cr, 0.61, 0.024);
			float ring_in = band_mask(cr, 0.36, 0.018);
			float ring_core = band_mask(cr, 0.15, 0.020);

			// 外环径向刻度线
			float tick_phase = abs(fract(norm_a * float(max(tick_count, 4))) - 0.5);
			float ticks = step(tick_phase, 0.09) * step(0.80, cr) * step(cr, 0.91);

			// 伪符文块环（硬朗像素断续刻痕）
			float rune_idx = floor(norm_a * 32.0);
			float rune_h = hash21(vec2(rune_idx, 3.7));
			float rune_p = abs(fract(norm_a * 32.0) - 0.5);
			float runes = step(0.32, rune_h) * step(rune_p, 0.28) * step(0.64, cr) * step(cr, 0.77);

			// 内接正反双多边形 / 六芒星 SDF
			float poly_a = abs(polygon_sdf(cp, 0.58, polygon_sides, 0.0));
			float poly_b = abs(polygon_sdf(cp, 0.58, polygon_sides, PI / float(max(polygon_sides, 3))));
			float hexagram = max(step(poly_a, 0.024), step(poly_b, 0.024));

			// 十字辅助基准线
			float spoke_phase = abs(fract(norm_a * 4.0) - 0.5);
			float spokes = step(spoke_phase, 0.03) * step(0.15, cr) * step(cr, 0.61);

			draw_mask = max(max(ring_outer, ring_sub), max(ring_mid, max(ring_in, ring_core)));
			draw_mask = max(draw_mask, max(ticks, max(runes, max(hexagram, spokes))));
			hot_mask = max(max(ring_core, hexagram * step(cr, 0.52)), ring_mid * 0.8);
		}

		// 展开进度（自中心向外硬裁剪）与噪声消散
		float unfurl_gate = step(cr, max(unfurl_progress * 1.04, 0.01));
		float dither = hash21(floor(snapped_uv * res * 0.5));
		float dissolve_gate = step(dissolve_progress, dither * 0.92 + 0.04);

		if (draw_mask < 0.5 || unfurl_gate < 0.5 || dissolve_gate < 0.5) {
			discard;
		}

		// 脉冲辉光波（HDR 赤红 -> 金橙 -> 炽白）
		float pulse = 0.80 + 0.26 * sin(anim_time * pulse_speed - cr * 8.0);
		float collapse_flare = 1.0 + collapse_progress * 1.45;
		vec3 base_col = mix(color_outer, color_inner, step(cr, 0.72));
		base_col = mix(base_col, color_hot, max(step(0.65, hot_mask), step(0.68, collapse_progress)));
		COLOR = vec4(base_col * pulse * hdr_boost * collapse_flare, 1.0);
	}
}
