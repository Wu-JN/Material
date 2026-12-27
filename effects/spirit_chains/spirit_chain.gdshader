shader_type canvas_item;
render_mode unshaded;

// Mix Color layer shader for interlocking metallic spirit chains.
// Uses explicit anim_time (never built-in clock) so hit-stop freezes and captures stay exact.
// No hdr_scale uniform on Mix layer so obsidian outlines and gold facets never wash out.

#include "res://common/pixel_vfx.gdshaderinc"

uniform sampler2D color_ramp : filter_nearest, repeat_disable;
uniform int ramp_steps = 6;
uniform float anim_time = 0.0;
uniform float chain_length_px = 120.0;
uniform float chain_width_px = 9.0;
uniform float link_pitch_px = 12.0;
uniform float pulse_pos = -0.5;
uniform float pulse_intensity = 0.0;
uniform float overload_level = 0.0;
uniform float depth_shade = 1.0;
uniform float shatter_progress = 0.0;
uniform float seed_offset = 0.0;

vec3 sc_ramp(int idx) {
	int safe_steps = max(ramp_steps, 1);
	int cidx = clamp(idx, 0, safe_steps - 1);
	return pvfx_sample_ramp(color_ramp, (float(cidx) + 0.5) / float(safe_steps), safe_steps);
}

void fragment() {
	float len_px = max(chain_length_px, 1.0);
	float wid_px = max(chain_width_px, 1.0);
	int pitch = max(int(floor(link_pitch_px + 0.5)), 4);

	// Quantize from the spear tip (UV.x = 1.0) so links pull cleanly out of the portal
	float px_from_tip = floor((1.0 - UV.x) * len_px);
	float px_y = floor(UV.y * wid_px);
	int link_idx = int(floor(px_from_tip / float(pitch)));
	int ix = pvfx_imod(int(px_from_tip), pitch);

	float half_h = (wid_px - 1.0) * 0.5;
	float yc = px_y - half_h;
	float ay = abs(yc);

	// O-link spans [0..o_right], leaving a crisp gap for the side-on I-link bar
	int o_right = clamp(int(floor(float(pitch) * 0.50 + 0.5)), 4, max(pitch - 3, 4));
	float hole_max_y = (wid_px >= 8.0) ? (half_h - 2.5) : max(half_h - 1.5, 0.4);
	float i_half_h = (wid_px >= 5.0) ? 1.05 : 0.55;

	bool in_o_box = (ix >= 0 && ix <= o_right) && (ay <= half_h + 0.01);
	bool is_o_corner = (ix == 0 || ix == o_right) && (ay >= half_h - 0.5);
	bool in_o_outer = in_o_box && !is_o_corner;

	bool in_o_hole = (ix >= 2 && ix <= o_right - 2) && (ay <= hole_max_y);
	bool in_o_inner_rim = (wid_px >= 8.0)
		&& (ix >= 2 && ix <= o_right - 2)
		&& (ay > hole_max_y && ay <= hole_max_y + 1.01);

	bool in_i_bar = (ix <= 1 || ix >= o_right - 1) && (ay <= i_half_h);

	bool hit_o = in_o_outer && !in_o_hole;
	bool hit_i = in_i_bar;

	if (!hit_o && !hit_i) {
		discard;
	}

	int base_idx = 0;

	if (hit_i) {
		// Side-on horizontal I-link threading cleanly through O-link ends
		bool is_i_cap = (ix == 1 || ix == o_right - 1);
		bool is_i_edge = (wid_px >= 5.0) && (ay >= 0.75);
		if (is_i_cap || is_i_edge) {
			base_idx = 0;
		} else {
			int glint_slot = pvfx_imod(link_idx + ix, 5);
			base_idx = (glint_slot == 0) ? 4 : 3;
		}
	} else {
		// Front-facing rounded chamfered O-link with top-bright / bottom-dark bevels
		bool is_o_outer_edge = (ix == 0 || ix == o_right) || (ay >= half_h - 0.5);
		if (is_o_outer_edge || in_o_inner_rim) {
			base_idx = 0;
		} else if (yc < -0.5) {
			// Upper sunlit bevel facet
			bool highlight = (ix >= 2 && ix <= o_right - 2 && yc <= -half_h + 1.25);
			base_idx = highlight ? 4 : 3;
			if (ix == 1 && yc <= -half_h + 1.25) {
				base_idx = 3;
			}
			if (ix == o_right - 1) {
				base_idx = 2;
			}
		} else if (yc > 0.5) {
			// Lower shaded bronze bevel facet
			bool deepest = (ix >= 2 && yc >= half_h - 1.25);
			base_idx = deepest ? 1 : 2;
		} else {
			// Vertical side struts around the hollow window
			base_idx = (ix <= 1) ? 2 : 1;
		}
	}

	float t_step = pvfx_step_time(anim_time, 18.0);
	float pulse_band = exp(-pow((UV.x - pulse_pos) / 0.14, 2.0)) * max(pulse_intensity, 0.0);
	float overload_jolt = clamp(overload_level, 0.0, 1.0)
		* (0.5 + 0.5 * sin(t_step * 28.0 + float(link_idx) * 2.1 + seed_offset));

	int final_idx = base_idx;
	if (base_idx > 0) {
		float boost = pulse_band * 1.6 + clamp(overload_level, 0.0, 1.0) * 0.9 + overload_jolt * 0.55;
		final_idx = clamp(base_idx + int(floor(boost + 0.35)), 1, max(ramp_steps - 1, 1));
	}

	vec3 col = sc_ramp(final_idx);

	// Keep darkest outline crisp while shading back-row chains by depth_shade
	if (final_idx > 0) {
		col *= clamp(depth_shade, 0.30, 1.0);
	}

	// Stage 4: shatter outward from chain center with Bayer ordered dissolve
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
			if (alpha < 0.72 && final_idx > 0) {
				col = sc_ramp(ramp_steps - 1);
			}
		}
	}

	COLOR = vec4(col, 1.0);
}
