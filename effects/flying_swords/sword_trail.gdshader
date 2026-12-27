shader_type canvas_item;

#include "res://common/pixel_vfx.gdshaderinc"

uniform sampler2D color_ramp : filter_nearest, repeat_disable;
uniform int ramp_steps = 6;
uniform float anim_time = 0.0;
uniform float trail_fade : hint_range(0.0, 1.0) = 1.0;
uniform float seed_offset = 0.0;
uniform float noise_turbulence : hint_range(0.0, 2.0) = 0.30;
uniform float hdr_scale : hint_range(0.1, 8.0) = 1.0;

void fragment() {
	if (trail_fade <= 0.0) {
		discard;
	}

	// Quantize ribbon UV into discrete pixel steps (28 along length, 5 across width)
	vec2 q_uv = vec2(
		(floor(UV.x * 28.0) + 0.5) / 28.0,
		(floor(UV.y * 5.0) + 0.5) / 5.0
	);

	float st = pvfx_step_time(anim_time, 20.0);
	float n = pvfx_value_noise(vec2(q_uv.x * 10.0 - st * 14.0, seed_offset * 5.3 + q_uv.y * 2.0));

	// Discretely stepped half-width tapering toward UV.x = 0 tail
	float raw_w = mix(0.10, 0.48, pow(q_uv.x, 0.72)) + (n - 0.5) * 0.12 * noise_turbulence * q_uv.x;
	float half_w = max(0.09, floor(raw_w * 5.0 + 0.5) / 5.0);
	float dist_y = abs(q_uv.y - 0.5);
	if (dist_y > half_w) {
		discard;
	}

	// Solid crisp ribbon on front 65% (q_uv.x > 0.35); Bayer dither strictly for tail & fade-out
	float tail_alpha = (q_uv.x > 0.35) ? 1.0 : clamp(q_uv.x / 0.35, 0.0, 1.0);
	float alpha = clamp(tail_alpha * trail_fade, 0.0, 1.0);
	if (alpha < 0.999 && pvfx_dither_discard(alpha, FRAGCOORD.xy)) {
		discard;
	}

	// Stepped dark-edge -> bright mid-core bands driven by color_ramp
	float core_ratio = 1.0 - clamp(dist_y / max(half_w, 0.1), 0.0, 1.0);
	float band = (core_ratio > 0.62) ? 0.78 : ((core_ratio > 0.26) ? 0.50 : 0.24);
	float ramp_t = clamp(band * (0.76 + 0.24 * q_uv.x), 0.0, 1.0);
	vec3 col = pvfx_sample_ramp(color_ramp, ramp_t, ramp_steps) * hdr_scale;
	COLOR = vec4(col, 1.0);
}
