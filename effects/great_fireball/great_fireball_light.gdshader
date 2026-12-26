shader_type canvas_item;
render_mode unshaded, blend_add;

// Light additive/HDR layer for GreatFireball (hot core, impact starburst flash & shockwave crest only).
// Shares exact pixel grid, occlusion clip, and field math with great_fireball.gdshader.
#include "res://common/pixel_vfx.gdshaderinc"
#include "great_fireball_field.gdshaderinc"

uniform sampler2D noise_tex : repeat_enable, filter_nearest;
uniform sampler2D color_ramp : filter_nearest, repeat_disable;
uniform int ramp_steps : hint_range(2, 16) = 5;

uniform vec4 light_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float light_strength : hint_range(0.0, 8.0) = 1.4;
uniform float glow_intensity : hint_range(0.0, 6.0) = 1.6;
uniform float light_scale : hint_range(0.0, 4.0) = 1.0;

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

	float core_mask = 0.0;
	if (flash_amount > 0.5) {
		core_mask = step(alpha_cutoff, heat) * (0.65 + 0.35 * smoothstep(0.45, 0.85, heat));
	} else {
		float core_raw = smoothstep(0.74, 0.95, heat);
		core_mask = floor(core_raw * 3.0 + 0.5) / 3.0;
		if (explode_progress > 0.001 && explode_progress < 0.45) {
			float r_norm = r_px / 64.0;
			float shock_r = mix(0.26, 0.94, pow(explode_progress, 0.42));
			float crest = (1.0 - smoothstep(0.02, 0.11, abs(r_norm - shock_r)))
				* (1.0 - smoothstep(0.18, 0.45, explode_progress))
				* step(alpha_cutoff, heat) * 0.45;
			core_mask = max(core_mask, floor(crest * 3.0 + 0.5) / 3.0);
		}
	}

	if (core_mask <= 0.001) {
		discard;
	}

	vec3 top_col = pvfx_sample_ramp(color_ramp, 0.95, ramp_steps);
	vec3 tint = mix(light_color.rgb, top_col, 0.65);

	float glow_factor = clamp((glow_intensity - 0.85) / 1.5, 0.12, 1.6);
	float base_gain = light_strength * light_scale * 0.26 * glow_factor;
	float flash_boost = (flash_amount > 0.5) ? 1.85 : 1.0;
	float hdr_mult = clamp(glow_intensity * 0.65, 0.45, 1.85);

	COLOR = vec4(tint * core_mask * base_gain * flash_boost * hdr_mult, 1.0);
}
