shader_type canvas_item;

#include "res://common/pixel_vfx.gdshaderinc"
#include "res://effects/talisman_array/talisman_card_math.gdshaderinc"

uniform sampler2D color_ramp : filter_nearest, repeat_disable;
uniform int ramp_steps = 6;
uniform float anim_time = 0.0;
uniform float step_fps = 24.0;
uniform vec2 card_px_size = vec2(11.0, 20.0);
uniform bool use_instance_custom = true;
uniform vec4 single_custom = vec4(0.37, 0.0, 0.0, 0.25);
uniform vec4 single_meta = vec4(0.0, 0.0, 1.0, 1.0);
uniform float noise_turbulence : hint_range(0.0, 2.0) = 0.45;
uniform vec4 light_color : source_color = vec4(1.0, 0.62, 0.22, 1.0);
uniform float hdr_scale : hint_range(0.1, 8.0) = 1.0;

varying flat vec4 v_custom;
varying flat vec4 v_meta;

void vertex() {
	v_custom = use_instance_custom ? INSTANCE_CUSTOM : single_custom;
	v_meta = use_instance_custom ? COLOR : single_meta;
}

void fragment() {
	float stepped_t = pvfx_step_time(anim_time, step_fps);
	vec4 res = tc_eval_card(UV, card_px_size, stepped_t, v_custom, v_meta, noise_turbulence);

	if (res.x <= 0.5) {
		discard;
	}

	vec3 col = pvfx_sample_ramp(color_ramp, res.y, ramp_steps);
	COLOR = vec4(col * hdr_scale, 1.0);
}
