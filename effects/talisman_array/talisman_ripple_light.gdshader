shader_type canvas_item;
render_mode blend_add;

#include "res://common/pixel_vfx.gdshaderinc"

uniform sampler2D color_ramp : filter_nearest, repeat_disable;
uniform int ramp_steps = 6;
uniform vec4 light_color : source_color = vec4(1.0, 0.62, 0.22, 1.0);
uniform float light_strength : hint_range(0.0, 4.0) = 0.50;
uniform float hdr_scale : hint_range(0.1, 8.0) = 1.25;

varying flat vec4 v_custom;

void vertex() {
	v_custom = INSTANCE_CUSTOM;
}

void fragment() {
	float progress = v_custom.x;
	float max_r = max(v_custom.y, 4.0);
	float active_alpha = v_custom.w;

	if (progress <= 0.001 || progress >= 0.999 || active_alpha <= 0.01) {
		discard;
	}

	vec2 grid = max(vec2(max_r * 2.0, max_r), vec2(4.0, 2.0));
	vec2 suv = pvfx_snap_uv(UV, grid);
	vec2 frag_px = floor(UV * grid);
	vec2 p = (suv - 0.5) * (max_r * 2.0);
	float r = length(p);

	float ease = 1.0 - pow(1.0 - clamp(progress, 0.0, 1.0), 1.9);
	float ring_r = max(1.0, ease * max_r);

	// Crisp continuous 1px-thick 2.5D ground ellipse ring (compensate 2:1 vertical pixel step)
	vec2 dir = (r > 0.001) ? (p / r) : vec2(1.0, 0.0);
	float half_w = mix(0.68, 1.05, abs(dir.y));
	if (abs(r - ring_r) > half_w) {
		discard;
	}

	float fade = (1.0 - smoothstep(0.32, 1.0, progress)) * clamp(active_alpha, 0.0, 1.0);
	if (pvfx_dither_discard(fade, frag_px)) {
		discard;
	}

	float sample_t = mix(0.92, 0.56, progress);
	vec3 ramp_col = pvfx_sample_ramp(color_ramp, sample_t, ramp_steps);
	vec3 glow_col = mix(ramp_col, light_color.rgb, 0.35);
	COLOR = vec4(glow_col * light_strength * hdr_scale, 1.0);
}
