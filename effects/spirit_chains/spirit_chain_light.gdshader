shader_type canvas_item;
render_mode blend_add, unshaded;

// Additive Light layer shader for spirit chains.
// Renders only the luminous pulse core, lock flash, overload filament, and shatter-edge glint.
// Shares exact link geometry and shatter dissolve math with spirit_chain.gdshader.

#include "res://common/pixel_vfx.gdshaderinc"

uniform sampler2D color_ramp : filter_nearest, repeat_disable;
uniform int ramp_steps = 6;
uniform float anim_time = 0.0;
uniform float chain_length_px = 120.0;
uniform float chain_width_px = 9.0;
uniform float link_pitch_px = 12.0;
uniform float pulse_pos = -0.5;
uniform float pulse_intensity = 0.0;
uniform float lock_flash = 0.0;
uniform float overload_level = 0.0;
uniform float depth_shade = 1.0;
uniform float shatter_progress = 0.0;
uniform float seed_offset = 0.0;

uniform vec4 light_color : source_color = vec4(1.0);
uniform float light_strength = 1.0;
uniform float glow_intensity = 1.6;

vec3 scl_ramp(int idx) {
	int safe_steps = max(ramp_steps, 1);
	int cidx = clamp(idx, 0, safe_steps - 1);
	return pvfx_sample_ramp(color_ramp, (float(cidx) + 0.5) / float(safe_steps), safe_steps);
}

void fragment() {
	float len_px = max(chain_length_px, 1.0);
	float wid_px = max(chain_width_px, 1.0);
	int pitch = max(int(floor(link_pitch_px + 0.5)), 4);

	float px_from_tip = floor((1.0 - UV.x) * len_px);
	float px_y = floor(UV.y * wid_px);
	int link_idx = int(floor(px_from_tip / float(pitch)));
	int ix = pvfx_imod(int(px_from_tip), pitch);

	float half_h = (wid_px - 1.0) * 0.5;
	float yc = px_y - half_h;
	float ay = abs(yc);

	int o_right = clamp(int(floor(float(pitch) * 0.50 + 0.5)), 4, max(pitch - 3, 4));
	float hole_max_y = (wid_px >= 8.0) ? (half_h - 2.5) : max(half_h - 1.5, 0.4);
	float i_half_h = (wid_px >= 5.0) ? 1.05 : 0.55;

	bool in_o_box = (ix >= 0 && ix <= o_right) && (ay <= half_h + 0.01);
	bool is_o_corner = (ix == 0 || ix == o_right) && (ay >= half_h - 0.5);
	bool in_o_outer = in_o_box && !is_o_corner;
	bool in_o_hole = (ix >= 2 && ix <= o_right - 2) && (ay <= hole_max_y);
	bool in_i_bar = (ix <= 1 || ix >= o_right - 1) && (ay <= i_half_h);

	bool hit_o = in_o_outer && !in_o_hole;
	bool hit_i = in_i_bar;
	bool hit_core = (ay <= 0.75);

	if (!hit_o && !hit_i && !hit_core) {
		discard;
	}

	// Exact same shatter center-break & Bayer dissolve as spirit_chain.gdshader
	float break_glint = 0.0;
	if (shatter_progress > 0.0) {
		float jitter = pvfx_hash21(vec2(float(link_idx) + seed_offset * 13.7, 3.17)) * 0.14;
		float dist_from_center = abs(UV.x - 0.5) * 2.0;
		float break_wave = shatter_progress * 1.15 - jitter;
		if (dist_from_center < break_wave) {
			float edge_band = clamp((break_wave - dist_from_center) * 5.0, 0.0, 1.0);
			float alpha = 1.0 - edge_band;
			if (shatter_progress > 0.75) {
				alpha *= clamp((1.0 - shatter_progress) * 4.0, 0.0, 1.0);
			}
			if (pvfx_dither_discard(alpha, FRAGCOORD.xy)) {
				discard;
			}
			break_glint = clamp((1.0 - alpha) * 1.4, 0.0, 1.0);
		} else if (dist_from_center < break_wave + 0.18) {
			break_glint = 1.0 - (dist_from_center - break_wave) / 0.18;
		}
	}

	float t_step = pvfx_step_time(anim_time, 20.0);
	float pulse_core = exp(-pow((UV.x - pulse_pos) / 0.09, 2.0)) * max(pulse_intensity, 0.0);
	float lock_glow = clamp(lock_flash, 0.0, 1.0) * (hit_core ? 0.95 : 0.45);

	float flicker = 0.55 + 0.45 * sin(t_step * 34.0 + px_from_tip * 0.55 + seed_offset * 5.1);
	float overload_filament = clamp(overload_level, 0.0, 1.0) * (hit_core ? 0.85 : 0.25) * flicker;

	float metal_mask = (hit_o || hit_i) ? 1.0 : 0.65;
	float core_focus = hit_core ? 1.0 : 0.45;
	float intensity = (pulse_core * core_focus + lock_glow + overload_filament + break_glint * 1.15) * metal_mask;

	if (intensity < 0.08) {
		discard;
	}

	vec3 hot_col = scl_ramp(ramp_steps - 1);
	vec3 mid_col = scl_ramp(max(ramp_steps - 2, 0));
	vec3 base_col = mix(mid_col * light_color.rgb, hot_col, clamp(intensity, 0.0, 1.0));

	float gain = clamp(depth_shade, 0.25, 1.0)
		* clamp(light_strength, 0.0, 2.5)
		* clamp(glow_intensity * 0.42, 0.0, 1.15);
	vec3 out_rgb = min(base_col * intensity * gain, vec3(0.95));

	if (max(out_rgb.r, max(out_rgb.g, out_rgb.b)) < 0.06) {
		discard;
	}

	COLOR = vec4(out_rgb, 1.0);
}
