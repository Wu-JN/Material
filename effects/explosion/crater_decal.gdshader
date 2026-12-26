shader_type canvas_item;

// ColorLayer (Mix): sculpted 2.5D terraced crater, rubble ejecta & obsidian crust plates.
// Glowing crack embers live in CraterEmberLight (crater_ember_light.gdshader, blend_add).
#include "res://common/pixel_vfx.gdshaderinc"
#include "crater_math.gdshaderinc"

uniform sampler2D color_ramp : filter_nearest, repeat_disable;
uniform float pixel_res : hint_range(32.0, 256.0) = 208.0;
uniform float decal_alpha : hint_range(0.0, 1.0) = 1.0;
uniform float seed_offset = 0.0;

void fragment() {
	if (decal_alpha <= 0.01) {
		discard;
	}
	float res = max(pixel_res, 16.0);
	vec2 px = floor(UV * res);
	if (pvfx_dither_discard(decal_alpha, FRAGCOORD.xy)) {
		discard;
	}
	vec2 p = ((px + 0.5) / res) * 2.0 - 1.0;

	int layer_id = 0;
	float glow_energy = 0.0;
	float crack_dist = 1.0;
	if (!crater_eval_detail(p, px, seed_offset, layer_id, glow_energy, crack_dist)) {
		discard;
	}

	vec3 c_deep = pvfx_sample_ramp(color_ramp, 0.0, 5);
	vec3 c_mid = pvfx_sample_ramp(color_ramp, 0.16, 5);
	vec3 c_hi = pvfx_sample_ramp(color_ramp, 0.30, 5);

	vec3 col = c_deep * 0.36;
	if (layer_id == 1) {
		col = c_mid * 0.44;
	} else if (layer_id == 2) {
		col = c_hi * 0.62;
	} else if (layer_id == 3) {
		col = c_deep * 0.30;
	} else if (layer_id == 4) {
		col = c_hi * 0.68;
	} else if (layer_id == 5) {
		col = c_deep * 0.24;
	} else if (layer_id == 6) {
		col = c_mid * 0.54;
	} else if (layer_id == 7) {
		col = mix(c_deep, c_mid, 0.35) * 0.40;
	} else if (layer_id == 8) {
		col = c_deep * 0.32;
	} else if (layer_id == 9) {
		col = c_deep * 0.16;
	}
	COLOR = vec4(col, 1.0);
}
