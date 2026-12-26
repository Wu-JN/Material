shader_type canvas_item;

// 硬朗像素番剧通天火柱 & 顶部翻滚火球穹顶 Shader
// 噪声 5 阶量化 floor(n * 5.0) / 5.0 + 5 色阶硬切（纯白→亮金→橘红→深赤→黑烟）
// shape_mode: 0 = 通天火柱, 1 = 顶部膨胀翻滚穹顶
uniform int shape_mode : hint_range(0, 1) = 0;
uniform vec2 pixel_res = vec2(76.0, 160.0);
uniform float anim_time = 0.0;
uniform float fps_step : hint_range(4.0, 30.0) = 16.0;
uniform float rise_progress : hint_range(0.0, 1.0) = 1.0;
uniform float expand_progress : hint_range(0.0, 1.0) = 1.0;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;
uniform float scroll_speed = 2.6;
uniform float turbulence : hint_range(0.0, 1.0) = 0.35;
uniform float heat_shift : hint_range(-1.0, 1.0) = 0.0;


float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}


float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}


float fbm_flame(vec2 p) {
	float v = value_noise(p) * 0.56;
	v += value_noise(p * 2.03 + vec2(4.1, 1.9)) * 0.29;
	v += value_noise(p * 4.11 - vec2(1.7, 3.3)) * 0.15;
	return v;
}


vec3 flame_palette_5step(float q) {
	// 严格 5 色阶硬切换：纯白 HDR → 亮金 HDR → 橘红 HDR → 深赤 → 黑烟
	if (q >= 0.80) {
		return vec3(2.8, 2.75, 2.55);
	}
	if (q >= 0.60) {
		return vec3(2.3, 1.72, 0.32);
	}
	if (q >= 0.40) {
		return vec3(1.85, 0.52, 0.10);
	}
	if (q >= 0.20) {
		return vec3(0.68, 0.09, 0.11);
	}
	return vec3(0.11, 0.08, 0.10);
}


void fragment() {
	vec2 res = max(pixel_res, vec2(8.0));
	vec2 snapped_uv = (floor(UV * res) + 0.5) / res;
	float step_t = floor(anim_time * max(fps_step, 1.0)) / max(fps_step, 1.0);

	if (dissolve_progress >= 0.999) {
		discard;
	}

	float raw_heat = 0.0;
	float dissolve_noise = 0.0;

	if (shape_mode == 0) {
		// 通天火柱：底边 (uv.y = 1.0) 向上冲天 rise_progress
		float y_from_bottom = 1.0 - snapped_uv.y;
		if (y_from_bottom > rise_progress) {
			discard;
		}
		float cx = abs(snapped_uv.x - 0.5) * 2.0; // 0 在中轴, 1 在边缘
		// 底部微阔，向上略微外张，营造狂暴能量喷柱感
		float base_flare = 0.28 * pow(clamp(1.0 - y_from_bottom * 3.0, 0.0, 1.0), 2.0);
		float half_width = clamp(0.42 + base_flare + 0.14 * y_from_bottom, 0.20, 0.95);
		float width_now = half_width * mix(1.0, 0.62, dissolve_progress * 0.75);

		float n = fbm_flame(vec2(snapped_uv.x * 5.2, y_from_bottom * 4.5 - step_t * scroll_speed));
		float n_edge = value_noise(vec2(y_from_bottom * 7.5 - step_t * scroll_speed * 1.4, snapped_uv.x * 2.0));
		dissolve_noise = n;

		float dist_norm = cx / max(width_now + (n_edge - 0.5) * turbulence, 0.12);
		raw_heat = (1.16 - dist_norm) * 0.80 + n * 0.42 - 0.18;
		// 柱顶锋芒稍微收束，底部保持极热炽白
		raw_heat += (1.0 - y_from_bottom) * 0.12;
		raw_heat -= smoothstep(rise_progress - 0.08, rise_progress, y_from_bottom) * 0.35;

		// 向上溶解侵蚀：自底向上按噪声掏空消散为暗红黑烟
		float erode_line = dissolve_progress * 1.28 - 0.14;
		if (y_from_bottom < erode_line + (n - 0.5) * 0.32 && dissolve_progress > 0.01) {
			discard;
		}
	} else {
		// 顶部翻滚膨胀火球穹顶
		vec2 p = snapped_uv * 2.0 - 1.0;
		p.y *= 1.12;
		float rad = max(expand_progress * 0.92, 0.05);
		float dist = length(p);
		float angle = atan(p.y, p.x);

		// 翻滚对流团块噪声
		float swirl_n = fbm_flame(vec2(p.x * 2.6, p.y * 2.4 + step_t * scroll_speed * 0.55));
		float lobe = value_noise(vec2(angle * 2.2 + step_t * 0.8, dist * 3.0 - step_t * 1.6));
		dissolve_noise = swirl_n;

		float deformed_dist = dist / max(rad + (lobe - 0.5) * turbulence * 0.72, 0.08);
		raw_heat = (1.18 - deformed_dist) * 0.84 + swirl_n * 0.46 - 0.22;
		// 穹顶底部更明亮，上部边缘更易翻卷出深赤与黑烟
		raw_heat += p.y * 0.14;

		// 溶解时由底部与外缘向顶部黑烟收拢消散
		float height_bias = (1.0 - snapped_uv.y) * 0.35;
		if (dissolve_progress > 0.01 && (swirl_n * 0.65 + height_bias) < dissolve_progress * 1.12) {
			discard;
		}
	}

	// 热力随溶解逐渐降至深赤/黑烟
	float cooled = raw_heat + heat_shift - dissolve_progress * 0.78;
	if (cooled < 0.08) {
		discard;
	}

	// 核心要求：严格 5 阶量化
	float quantized = floor(clamp(cooled, 0.0, 0.999) * 5.0) / 5.0;
	COLOR = vec4(flame_palette_5step(quantized), 1.0);
}
