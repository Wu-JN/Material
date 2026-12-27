shader_type canvas_item;
render_mode unshaded;

// Mix Color layer shader for the razor-sharp barbed diamond-lance pixel spearhead (+X).
// No hdr_scale uniform on Mix layer so obsidian outlines and metallic bevels stay sharp.

#include "res://common/pixel_vfx.gdshaderinc"

uniform sampler2D color_ramp : filter_nearest, repeat_disable;
uniform int ramp_steps = 6;
uniform vec2 canvas_size = vec2(16.0, 10.0);
uniform float overload_level = 0.0;
uniform float depth_shade = 1.0;
uniform float shatter_progress = 0.0;
uniform float seed_offset = 0.0;

vec3 sp_ramp(int idx) {
	int safe_steps = max(ramp_steps, 1);
	int cidx = clamp(idx, 0, safe_steps - 1);
	return pvfx_sample_ramp(color_ramp, (float(cidx) + 0.5) / float(safe_steps), safe_steps);
}

// Logical 16x10 pixel mask for a rear-barbed diamond-lance pointing +X (tip +7.5, base -6.5)
bool sp_inside(int ix, int iy) {
	if (ix < 1 || ix > 15 || iy < 0 || iy > 9) {
		return false;
	}
	int d = min(iy, 9 - iy); // 0 = outer row (+-4.5), 4 = center spine (+-0.5)
	if (ix == 1) { return d >= 4; }
	if (ix == 2) { return d >= 3; }
	if (ix == 3) { return d == 0 || d == 1 || d >= 3; } // hooked barb tip with notch at d==2
	if (ix == 4) { return true; }
	if (ix == 5 || ix == 6) { return d >= 1; }
	if (ix >= 7 && ix <= 9) { return d >= 2; }
	if (ix >= 10 && ix <= 12) { return d >= 3; }
	return d >= 4; // ix 13..15 lance needle
}

void fragment() {
	vec2 safe_size = max(canvas_size, vec2(1.0));
	vec2 p = pvfx_pixel_pos(UV, safe_size, safe_size * 0.5);
	vec2 p_design = p * (vec2(16.0, 10.0) / safe_size);

	int ix = int(floor(p_design.x + 8.0));
	int iy = int(floor(p_design.y + 5.0));

	if (!sp_inside(ix, iy)) {
		discard;
	}

	bool is_edge = !sp_inside(ix - 1, iy)
		|| !sp_inside(ix + 1, iy)
		|| !sp_inside(ix, iy - 1)
		|| !sp_inside(ix, iy + 1);

	int d = min(iy, 9 - iy);
	bool upper = (iy < 5);

	int base_idx = 0;

	// Preserve a gleaming needle glint right behind the extreme +7.5 tip pixel
	if (ix == 14 && d == 4) {
		base_idx = upper ? 4 : 2;
	} else if (ix == 13 && d == 4) {
		base_idx = upper ? 5 : 3;
	} else if (is_edge) {
		base_idx = 0;
	} else if (d == 4) {
		// Luminous center spine
		if (upper) {
			base_idx = (ix >= 3 && ix <= 11) ? 5 : 4;
		} else {
			base_idx = (ix >= 4 && ix <= 10) ? 3 : 2;
		}
	} else if (upper) {
		// Bright upper metallic bevel
		base_idx = (ix >= 5 && ix <= 8 && d >= 2) ? 4 : 3;
	} else {
		// Dark lower metallic bevel
		base_idx = (ix >= 5 && ix <= 7 && d >= 2) ? 2 : 1;
	}

	int final_idx = base_idx;
	if (base_idx > 0 && overload_level > 0.0) {
		float ov = clamp(overload_level, 0.0, 1.0);
		float flick = 0.75 + 0.25 * pvfx_hash11(float(ix) * 3.1 + seed_offset * 19.3);
		final_idx = clamp(base_idx + int(floor(ov * flick * 1.8 + 0.3)), 1, max(ramp_steps - 1, 1));
	}

	vec3 col = sp_ramp(final_idx);

	if (final_idx > 0) {
		col *= clamp(depth_shade, 0.35, 1.0);
	}

	if (shatter_progress > 0.0) {
		float jitter = pvfx_hash21(vec2(float(ix) + seed_offset * 7.3, float(iy) + 2.9)) * 0.28;
		float alpha = 1.0 - clamp((shatter_progress * 1.25 - jitter), 0.0, 1.0);
		if (pvfx_dither_discard(alpha, FRAGCOORD.xy)) {
			discard;
		}
		if (alpha < 0.7 && final_idx > 0) {
			col = sp_ramp(ramp_steps - 1);
		}
	}

	COLOR = vec4(col, 1.0);
}
