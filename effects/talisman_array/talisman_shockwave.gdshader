shader_type canvas_item;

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
	float ring_w = mix(24.0, 11.0, burst_progress);
	float r_mod = r + turb * (12.0 + 12.0 * noise_turbulence) * (0.4 + 0.6 * burst_progress);
	float d = r_mod - ring_r;

	float fade = 1.0 - smoothstep(0.55, 1.0, burst_progress);
	float sample_t = -1.0;
	float alpha = 0.0;

	// Outer scorch + stepped spirit-fire shockwave bands (erupts past 104px formation)
	if (d >= -ring_w && d <= 8.5) {
		if (d > 4.2) {
			// Crisp strong outer dark scorch rim broken by Bayer dither as wave dissipates
			sample_t = 0.04;
			alpha = fade * (1.0 - smoothstep(4.2, 8.5, d));
		} else if (d > 1.2) {
			sample_t = mix(0.36, 0.20, burst_progress);
			alpha = fade;
		} else if (d > -3.8) {
			// Hottest leading wave crest
			sample_t = mix(0.95, 0.74, burst_progress);
			alpha = fade;
		} else if (d > -9.2) {
			sample_t = mix(0.68, 0.44, burst_progress);
			alpha = fade * 0.96;
		} else {
			// Inner trailing flame wake with Bayer dithering
			float wake = 1.0 - smoothstep(-9.2, -ring_w, d);
			sample_t = mix(0.34, 0.14, clamp((-d - 9.2) / max(ring_w - 9.2, 1.0), 0.0, 1.0));
			alpha = fade * wake * 0.88;
		}
	}

	// Brief initial center blast disc
	if (burst_progress < 0.24) {
		float core_r = mix(20.0, 38.0, burst_progress / 0.24);
		if (r_mod < core_r) {
			float core_fade = 1.0 - (burst_progress / 0.24);
			float core_t = (r_mod < core_r * 0.5) ? 0.96 : 0.72;
			if (core_t > sample_t) {
				sample_t = core_t;
				alpha = max(alpha, core_fade * (1.0 - smoothstep(core_r * 0.55, core_r, r_mod)));
			}
		}
	}

	if (sample_t < 0.0 || pvfx_dither_discard(alpha, frag_px)) {
		discard;
	}

	vec3 col = pvfx_sample_ramp(color_ramp, sample_t, ramp_steps);
	COLOR = vec4(col * hdr_scale, 1.0);
}
