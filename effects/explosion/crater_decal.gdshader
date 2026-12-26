shader_type canvas_item;

// 2.5D 地面焦黑弹坑与赤红余温裂纹冷却 Shader（零外部 PNG 依赖）
uniform float pixel_res : hint_range(32.0, 192.0) = 96.0;
uniform float ember_heat : hint_range(0.0, 1.0) = 1.0;
uniform float decal_alpha : hint_range(0.0, 1.0) = 1.0;
uniform vec3 color_char = vec3(0.08, 0.06, 0.07);
uniform vec3 color_scorch = vec3(0.18, 0.11, 0.10);
uniform vec3 color_ember = vec3(1.65, 0.28, 0.08);
uniform vec3 color_hot = vec3(2.2, 0.95, 0.25);


float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}


// 4x4 Bayer 有序像素抖动阈值（用于硬裁剪淡出，无半透明灰边）
float bayer4(vec2 pixel_pos) {
	int x = int(mod(pixel_pos.x, 4.0));
	int y = int(mod(pixel_pos.y, 4.0));
	int idx = y * 4 + x;
	float m[16] = float[](
		0.0, 8.0, 2.0, 10.0,
		12.0, 4.0, 14.0, 6.0,
		3.0, 11.0, 1.0, 9.0,
		15.0, 7.0, 13.0, 5.0
	);
	return (m[idx] + 0.5) / 16.0;
}


void fragment() {
	float res = max(pixel_res, 16.0);
	vec2 px = floor(UV * res);
	vec2 snapped_uv = (px + 0.5) / res;
	vec2 p = snapped_uv * 2.0 - 1.0;
	float r = length(p);
	float angle = atan(p.y, p.x);

	if (decal_alpha <= 0.01) {
		discard;
	}

	// 锯齿轮廓不规则焦黑弹坑边界
	float sector = floor((angle + PI) / TAU * 20.0);
	float rim_noise = (hash21(vec2(sector, 2.3)) - 0.5) * 0.14;
	float grit = (hash21(px) - 0.5) * 0.06;
	float crater_r = 0.88 + rim_noise + grit;

	if (r > crater_r || bayer4(px) >= decal_alpha) {
		discard;
	}

	// 放射状焦土裂纹
	float crack_a = abs(fract((angle + PI) / TAU * 9.0 + hash21(vec2(floor(r * 6.0), 7.1)) * 0.18) - 0.5);
	float cracks = step(crack_a, 0.065) * step(0.08, r) * step(r, 0.72);
	float inner_basin = step(r, 0.56 + grit * 1.4);
	float core_pool = step(r, 0.24 + rim_noise * 0.35);

	// 基底焦黑弹坑分层
	vec3 col = mix(color_scorch, color_char, inner_basin);
	// 余温冷却：裂纹与坑心由炽金 -> 赤红 -> 焦炭黑
	float glow_mask = max(cracks * (1.0 - r * 0.65), core_pool * 0.92) * ember_heat;
	if (glow_mask > 0.55) {
		col = color_hot;
	} else if (glow_mask > 0.22) {
		col = color_ember;
	} else if (cracks > 0.5) {
		col = vec3(0.04, 0.02, 0.03);
	}

	COLOR = vec4(col, 1.0);
}
