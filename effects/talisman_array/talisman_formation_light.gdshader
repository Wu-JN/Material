shader_type canvas_item;
render_mode blend_add;

#include "res://common/pixel_vfx.gdshaderinc"
#include "res://effects/talisman_array/talisman_formation_math.gdshaderinc"

uniform sampler2D color_ramp : filter_nearest, repeat_disable;
uniform int ramp_steps = 6;
uniform float anim_time = 0.0;
uniform float step_fps = 24.0;
uniform float seed_offset = 0.0;
uniform vec2 pixel_grid = vec2(208.0, 104.0);
uniform float unfold_progress : hint_range(0.0, 1.0) = 0.0;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;
uniform float charge_boost : hint_range(0.0, 1.5) = 0.0;
uniform float noise_turbulence : hint_range(0.0, 2.0) = 0.45;
uniform vec4 light_color : source_color = vec4(1.0, 0.62, 0.22, 1.0);
uniform float hdr_scale : hint_range(0.1, 8.0) = 1.0;
uniform float light_strength : hint_range(0.0, 4.0) = 0.48;

void fragment() {
	vec2 suv = pvfx_snap_uv(UV, pixel_grid);
	vec2 frag_px = floor(UV * max(pixel_grid, vec2(1.0)));
	vec2 p = (suv - 0.5) * 208.0;
	float stepped_t = pvfx_step_time(anim_time, step_fps);

	vec4 res = tf_eval_formation(
		p,
		frag_px,
		stepped_t,
		seed_offset,
		unfold_progress,
		dissolve_progress,
		charge_boost,
		noise_turbulence
	);

	// Light layer illuminates ONLY glowing rune veins, wavefront, and intense thin burn rims.
	if (res.x <= 0.5 || res.w < 1.5 || res.z <= 0.01) {
		discard;
	}

	float is_burn = (res.w > 3.5) ? 1.0 : 0.0;
	if (is_burn > 0.5 && res.z < 0.5) {
		discard;
	}

	float sample_t = mix(clamp(max(res.y, 0.68), 0.0, 1.0), 0.86, is_burn);
	vec3 ramp_col = pvfx_sample_ramp(color_ramp, sample_t, ramp_steps);
	vec3 glow_col = mix(ramp_col, light_color.rgb, 0.35);
	float gain = res.z * light_strength * hdr_scale * mix(1.0, 1.35, is_burn);
	COLOR = vec4(glow_col * gain, 1.0);
}
