shader_type canvas_item;

// ColorLayer (Mix): fluffy 3D-shaded cumulus smoke with warm inner fire bounce light
// and 4x4 ordered Bayer dithering seamlessly blending the roaring fire chamber into smoke.
#include "res://common/pixel_vfx.gdshaderinc"
#include "explosion_cloud_field.gdshaderinc"

uniform sampler2D color_ramp : filter_nearest, repeat_disable;
uniform vec2 pixel_res = vec2(320.0, 220.0);
uniform float anim_time = 0.0;
uniform float fps_step : hint_range(4.0, 30.0) = 16.0;
uniform float rise_progress : hint_range(0.0, 1.0) = 1.0;
uniform float cascade_progress : hint_range(0.0, 1.0) = 1.0;
uniform float surge_progress : hint_range(0.0, 1.0) = 1.0;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;
uniform float beam_collapse : hint_range(0.0, 1.0) = 0.0;
uniform float scroll_speed = 1.8;
uniform float noise_turbulence : hint_range(0.0, 2.0) = 0.55;
uniform float heat_shift : hint_range(-1.0, 1.0) = 0.0;
uniform vec2 domain_offset = vec2(0.0, 0.0);
uniform float glow_intensity : hint_range(0.0, 6.0) = 2.2;

void fragment() {
	if (dissolve_progress >= 0.999) {
		discard;
	}
	vec2 res = max(pixel_res, vec2(8.0));
	vec2 snapped_uv = pvfx_snap_uv(UV, res);
	float step_t = pvfx_step_time(anim_time, max(fps_step, 1.0));

	float fire_density = 0.0;
	float smoke_shade = 0.0;
	float warm_bounce = 0.0;
	if (!cloud_eval_field(
		snapped_uv, res, step_t,
		rise_progress, cascade_progress, surge_progress, dissolve_progress, beam_collapse,
		scroll_speed, noise_turbulence, heat_shift, domain_offset,
		fire_density, smoke_shade, warm_bounce
	)) {
		discard;
	}

	if (dissolve_progress > 0.58 && pvfx_dither_discard(clamp((1.0 - dissolve_progress) * 2.45, 0.0, 1.0), FRAGCOORD.xy)) {
		discard;
	}

	// Derive 4-step volumetric smoke + warm bounce + 5-tier fire strictly from VfxPalette.
	vec3 c0 = pvfx_sample_ramp(color_ramp, 0.05, 5);
	vec3 c1 = pvfx_sample_ramp(color_ramp, 0.25, 5);
	vec3 c2 = pvfx_sample_ramp(color_ramp, 0.50, 5);
	vec3 c3 = pvfx_sample_ramp(color_ramp, 0.75, 5);
	vec3 c4 = pvfx_sample_ramp(color_ramp, 0.95, 5);

	float l0 = dot(c0, vec3(0.299, 0.587, 0.114));
	float l4 = dot(c4, vec3(0.299, 0.587, 0.114));
	vec3 s_base = mix(vec3(l0), c0, 0.38);
	vec3 smoke_deep = s_base * 0.62;
	vec3 smoke_dark = s_base * 1.05 + vec3(0.03);
	vec3 smoke_mid = mix(s_base * 1.65 + vec3(0.08), vec3(l4) * 0.42, 0.45);
	vec3 smoke_hi = mix(smoke_mid, mix(vec3(l4), c4, 0.22) * 0.70, 0.55);

	// Warm inner bounce tones bridge cool smoke smoothly into roaring fire.
	vec3 bounce_dark = mix(smoke_dark, c1, 0.55);
	vec3 bounce_warm = mix(c1, c2, 0.38);

	float bayer = pvfx_bayer4(FRAGCOORD.xy) - 0.5;

	// 1) 4-step Bayer-dithered spherical smoke volume (no hard black contour cuts).
	float s_idx = floor(clamp(smoke_shade * 3.6 + bayer * 0.72, 0.0, 3.0));
	vec3 col = s_idx >= 3.0 ? smoke_hi : (s_idx >= 2.0 ? smoke_mid : (s_idx >= 1.0 ? smoke_dark : smoke_deep));

	// 2) Fire-facing inner bounce light (Bayer-dithered ember rim on smoke puffs).
	float b_val = warm_bounce + bayer * 0.24;
	if (b_val > 0.64) {
		col = mix(col, bounce_warm, 0.68);
	} else if (b_val > 0.34) {
		col = mix(col, bounce_dark, 0.65);
	}

	// 3) Roaring fire chamber -> warm smoke transition via ordered Bayer dithering.
	float f_val = fire_density + bayer * 0.18;
	if (f_val >= 0.84) {
		col = c4;
	} else if (f_val >= 0.66) {
		col = c3;
	} else if (f_val >= 0.48) {
		col = c2;
	} else if (f_val >= 0.32) {
		col = c1;
	} else if (f_val >= 0.20) {
		col = bounce_dark;
	}

	COLOR = vec4(col, 1.0);
}
