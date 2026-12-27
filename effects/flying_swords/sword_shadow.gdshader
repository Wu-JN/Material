shader_type canvas_item;

#include "res://common/pixel_vfx.gdshaderinc"

uniform sampler2D color_ramp : filter_nearest, repeat_disable;
uniform int ramp_steps = 6;
uniform float dissolve : hint_range(0.0, 1.0) = 0.0;
uniform float shadow_alpha : hint_range(0.0, 1.0) = 0.56;
uniform float anim_time = 0.0;

void fragment() {
	if (dissolve >= 1.0 || shadow_alpha <= 0.0) {
		discard;
	}

	// Discrete pixel circle SDF on 18x18 grid (squashed 2:1 externally by VfxSpace.ground_scale())
	vec2 p = floor(UV * vec2(18.0)) + 0.5 - vec2(9.0);
	float pulse = sin(pvfx_step_time(anim_time, 12.0) * 3.0) * 0.08;
	if (length(p) > 7.2 + pulse) {
		discard;
	}

	if (pvfx_dither_discard(1.0 - dissolve, FRAGCOORD.xy)) {
		discard;
	}

	vec3 col = pvfx_sample_ramp(color_ramp, 0.0, ramp_steps);
	COLOR = vec4(col, shadow_alpha);
}
