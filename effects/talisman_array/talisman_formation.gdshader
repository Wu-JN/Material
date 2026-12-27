shader_type canvas_item;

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

	if (res.x <= 0.5) {
		discard;
	}

	vec3 col = pvfx_sample_ramp(color_ramp, res.y, ramp_steps);
	COLOR = vec4(col * hdr_scale, 1.0);
}
