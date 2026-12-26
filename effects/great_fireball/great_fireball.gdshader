shader_type canvas_item;
render_mode unshaded;

// Color entity layer for GreatFireball (Mix blend, LDR only, palette-driven stepped ramp + Bayer dither).
// Explicit anim_time driven from GDScript keeps hit-stops and frame captures deterministic.
#include "res://common/pixel_vfx.gdshaderinc"
#include "great_fireball_field.gdshaderinc"

uniform sampler2D noise_tex : repeat_enable, filter_nearest;
uniform sampler2D color_ramp : filter_nearest, repeat_disable;
uniform int ramp_steps : hint_range(2, 16) = 5;

uniform vec2 canvas_size = vec2(176.0, 128.0);
uniform vec2 origin_px = vec2(112.0, 64.0);
uniform float anim_time = 0.0;
uniform float anim_fps : hint_range(0.0, 60.0, 1.0) = 16.0;
uniform float seed_offset = 0.0;

uniform float launch_progress : hint_range(0.0, 1.0) = 1.0;
uniform float nozzle_x : hint_range(-108.0, -8.0) = -14.0;
uniform float jet_presence : hint_range(0.0, 1.0) = 0.0;
uniform float explode_progress : hint_range(0.0, 1.0) = 0.0;
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;

uniform float use_occlusion = 0.0;
uniform float occlusion_dists[64];

uniform float flow_speed : hint_range(0.0, 6.0) = 1.35;
uniform float alpha_cutoff : hint_range(0.05, 0.5) = 0.15;
uniform float noise_turbulence : hint_range(0.0, 2.0) = 0.55;

void fragment() {
	vec2 grid_px = floor(UV * max(canvas_size, vec2(1.0)));
	vec2 pos = pvfx_pixel_pos(UV, canvas_size, origin_px);
	float r_px = length(pos);
	float t = pvfx_step_time(anim_time, anim_fps);
	float turb_scale = clamp(noise_turbulence / 0.55, 0.15, 2.5);

	float heat = 0.0;
	if (explode_progress <= 0.001) {
		heat = gf_compute_flight_heat(
			pos,
			t,
			flow_speed,
			launch_progress,
			nozzle_x,
			jet_presence,
			turb_scale,
			seed_offset,
			noise_tex
		);
	} else {
		float r_norm = r_px / 64.0;
		float max_r_norm = 1.0;
		if (use_occlusion > 0.5) {
			float ang = atan(pos.y, pos.x);
			float norm_ang = (ang + PI) / TAU;
			float fidx = norm_ang * 64.0 - 0.5;
			int i0 = pvfx_imod(int(floor(fidx)), 64);
			int i1 = pvfx_imod(i0 + 1, 64);
			float frac = fract(fidx);
			max_r_norm = mix(occlusion_dists[i0], occlusion_dists[i1], frac);
			if (r_norm > max_r_norm) {
				discard;
			}
		}
		heat = gf_compute_explosion_heat(
			pos,
			r_px,
			explode_progress,
			use_occlusion,
			max_r_norm,
			turb_scale,
			seed_offset,
			noise_tex
		);
	}

	if (heat < alpha_cutoff) {
		discard;
	}

	// Crisp 4x4 ordered Bayer edge/dissolve dither (no soft translucent mush)
	float edge_fade = clamp((heat - alpha_cutoff) / 0.10, 0.0, 1.0);
	float tail_fade = 1.0 - smoothstep(0.72, 1.0, explode_progress) * 0.65;
	if (heat < alpha_cutoff + 0.10 || explode_progress > 0.65) {
		if (pvfx_dither_discard(edge_fade * tail_fade, grid_px)) {
			discard;
		}
	}

	// Stepped palette ramp mapping (zero hardcoded RGB)
	float ramp_t = 0.08;
	if (flash_amount > 0.5) {
		ramp_t = 0.95;
	} else if (heat >= 0.82) {
		ramp_t = 0.92;
	} else if (heat >= 0.64) {
		ramp_t = 0.72;
	} else if (heat >= 0.44) {
		ramp_t = 0.52;
	} else if (heat >= 0.26) {
		ramp_t = 0.30;
	}

	vec3 final_col = pvfx_sample_ramp(color_ramp, ramp_t, ramp_steps);
	COLOR = vec4(final_col, 1.0);
}
