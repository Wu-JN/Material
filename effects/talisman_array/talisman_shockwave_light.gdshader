shader_type canvas_item;
render_mode blend_add;

#include "res://common/pixel_vfx.gdshaderinc"

uniform sampler2D color_ramp : filter_nearest, repeat_disable;
uniform int ramp_steps = 6;
uniform float anim_time = 0.0;
uniform float step_fps = 24.0;
uniform float seed_offset = 0.0;
uniform vec2 pixel_grid = vec2(264.0, 132.0);
uniform float burst_progress : hint_range(0.0, 1.0) = 0.0;
uniform float noise_turbulence : hint_range(0.0, 2.0) = 0.45;
uniform vec4 light_color : source_color = vec4(1.0, 0.62, 0.22, 1.0);
uniform float hdr_scale : hint_range(0.1, 8.0) = 1.0;
uniform float light_strength : hint_range(0.0, 4.0) = 0.52;

void fragment() {
	if (burst_progress <= 0.001 || burst_progress >= 0.999) {
		discard;
	}

	vec2 suv = pvfx_snap_uv(UV, pixel_grid);
	vec2 frag_px = floor(UV * max(pixel_grid, vec2(1.0)));
	vec2 p = (suv - 0.5) * pixel_grid.x;
	float r = length(p);
	float stepped_t = pvfx_step_time(anim_time, step_fps);

	vec2 dir = (r > 0.001) ? (p / r) : vec2(1.0, 0.0);
	float n_cart = pvfx_fbm3(p * 0.048 + vec2(seed_offset * 4.3, stepped_t * 1.4));
	float n_dir = pvfx_fbm3(dir * 3.8 + vec2(burst_progress * 2.2, seed_offset * 2.1));
	float turb = mix(n_cart, n_dir, 0.45) - 0.5;

	float ease = 1.0 - pow(1.0 - burst_progress, 2.2);
	float ring_r = mix(14.0, 122.0, ease);
	float r_mod = r + turb * (12.0 + 12.0 * noise_turbulence) * (0.4 + 0.6 * burst_progress);
	float d = abs(r_mod - (ring_r - 1.3));

	float crest_w = mix(4.6, 2.2, burst_progress);
	float fade = 1.0 - smoothstep(0.48, 1.0, burst_progress);
	float intensity = 0.0;
	float sample_t = 0.88;

	// Thin hottest wave crest
	if (d <= crest_w) {
		intensity = (1.0 - d / max(crest_w, 0.01)) * fade;
		sample_t = mix(0.96, 0.72, burst_progress);
	}

	// Brief initial center flare
	if (burst_progress < 0.20) {
		float flare_r = mix(18.0, 30.0, burst_progress / 0.20);
		if (r_mod < flare_r) {
			float ff = (1.0 - burst_progress / 0.20) * (1.0 - r_mod / flare_r);
			if (ff > intensity) {
				intensity = ff;
				sample_t = 0.96;
			}
		}
	}

	if (intensity <= 0.02 || pvfx_dither_discard(intensity, frag_px)) {
		discard;
	}

	vec3 ramp_col = pvfx_sample_ramp(color_ramp, sample_t, ramp_steps);
	vec3 glow_col = mix(ramp_col, light_color.rgb, 0.35);
	vec3 out_rgb = glow_col * (intensity * light_strength * hdr_scale);
	float out_a = clamp(max(out_rgb.r, max(out_rgb.g, out_rgb.b)), 0.0, 1.0);
	if (out_a < 0.02) {
		discard;
	}
	COLOR = vec4(out_rgb, out_a);
}
