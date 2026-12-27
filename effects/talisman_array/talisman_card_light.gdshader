shader_type canvas_item;
render_mode blend_add;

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
uniform float light_strength : hint_range(0.0, 4.0) = 0.58;

varying flat vec4 v_custom;
varying flat vec4 v_meta;

void vertex() {
	v_custom = use_instance_custom ? INSTANCE_CUSTOM : single_custom;
	v_meta = use_instance_custom ? COLOR : single_meta;
}

void fragment() {
	float stepped_t = pvfx_step_time(anim_time, step_fps);
	vec4 res = tc_eval_card(UV, card_px_size, stepped_t, v_custom, v_meta, noise_turbulence);

	// Light layer emits ONLY along calligraphy, gold accents, flash pop, and burn ember rim.
	if (res.x <= 0.5 || res.w < 1.5 || res.z < 0.02) {
		discard;
	}

	bool is_burn_ember = (res.w > 3.5 && res.y < 0.45);
	float glow_t = mix(0.48, 0.94, clamp(v_custom.w * 0.7 + v_custom.y, 0.0, 1.0));
	float sample_t = is_burn_ember ? 0.86 : glow_t;
	vec3 ramp_col = pvfx_sample_ramp(color_ramp, sample_t, ramp_steps);
	vec3 glow_col = mix(ramp_col, light_color.rgb, 0.35);
	float gain = res.z * light_strength * hdr_scale * (is_burn_ember ? 1.3 : 1.0);
	vec3 out_rgb = glow_col * gain;
	float out_a = clamp(max(out_rgb.r, max(out_rgb.g, out_rgb.b)), 0.0, 1.0);
	if (out_a < 0.02) {
		discard;
	}
	COLOR = vec4(out_rgb, out_a);
}
