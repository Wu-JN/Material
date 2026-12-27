shader_type canvas_item;
render_mode blend_add;

#include "res://common/pixel_vfx.gdshaderinc"

uniform sampler2D color_ramp : filter_nearest, repeat_disable;
uniform int ramp_steps = 6;
uniform vec4 light_color : source_color = vec4(1.0);
uniform float light_strength = 0.70;
uniform float glow_intensity = 1.65;
uniform float anim_time = 0.0;
uniform float trail_fade : hint_range(0.0, 1.0) = 1.0;
uniform float seed_offset = 0.0;

void fragment() {
	if (trail_fade <= 0.0) {
		discard;
	}

	vec2 q_cell = vec2(floor(UV.x * 28.0), floor(UV.y * 5.0));
	vec2 q_uv = (q_cell + 0.5) / vec2(28.0, 5.0);
	float st = pvfx_step_time(anim_time, 20.0);

	// Continuous additive core stripe on front 60%, tapering cleanly toward tail
	float dist_y = abs(q_uv.y - 0.5);
	float core_w = (q_uv.x > 0.40) ? 0.22 : 0.11;
	float core = step(dist_y, core_w);
	float core_alpha = core * ((q_uv.x > 0.40) ? 1.0 : clamp(q_uv.x / 0.40, 0.0, 1.0));

	// Discrete traveling pixel sparkles primarily trailing along the ribbon
	float spark_hash = pvfx_hash21(vec2(q_cell.x - floor(st * 18.0), q_cell.y + seed_offset * 11.3));
	float spark = step(0.84, spark_hash) * step(0.14, q_uv.x) * step(q_uv.x, 0.72) * step(dist_y, 0.36);

	float alpha = clamp(max(core_alpha, spark * 0.90) * trail_fade, 0.0, 1.0);
	if (alpha <= 0.0 || (alpha < 0.999 && pvfx_dither_discard(alpha, FRAGCOORD.xy))) {
		discard;
	}

	float ramp_t = (spark > core) ? 0.98 : clamp(0.76 + q_uv.x * 0.22, 0.0, 1.0);
	vec3 ramp_col = pvfx_sample_ramp(color_ramp, ramp_t, ramp_steps);
	vec3 col = mix(ramp_col, light_color.rgb, 0.32) * (0.34 + 0.20 * q_uv.x);
	COLOR = vec4(col * light_strength * glow_intensity, 1.0);
}
