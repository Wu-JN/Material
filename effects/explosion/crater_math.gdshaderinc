// Shared deterministic 2.5D terraced crater, rubble ejecta, obsidian crust & crack geometry.
// Caller shader must include "res://common/pixel_vfx.gdshaderinc" BEFORE this file.

float crater_zigzag_noise(float x, float s) {
	float i = floor(x);
	float f = fract(x);
	float a = pvfx_hash21(vec2(i, s));
	float b = pvfx_hash21(vec2(i + 1.0, s));
	return mix(a, b, f) - 0.5;
}

float crater_wrap_angle_diff(float a, float b) {
	return abs(mod(a - b + PI, TAU) - PI);
}

// Quantized volcanic crust fracture seam (0 on glowing seam, 1 on solid dark obsidian island).
float crater_crust_seam(vec2 p, float seed_offset) {
	vec2 gp = p * 17.0 + vec2(seed_offset * 0.7, seed_offset * 1.1);
	vec2 cell = floor(gp);
	vec2 f = fract(gp);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 nb = vec2(float(x), float(y));
			vec2 pt = nb + vec2(
				pvfx_hash21(cell + nb + vec2(3.1, 7.7)),
				pvfx_hash21(cell + nb + vec2(9.3, 2.5))
			) * 0.76 + 0.12 - f;
			float d = length(pt);
			if (d < d1) {
				d2 = d1;
				d1 = d;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return d2 - d1;
}

// Evaluates 2.5D recessed terraced crater channels:
// layer_id: 0 = empty, 1 = ejecta dust, 2 = rubble lit, 3 = rubble shadow,
//           4 = rim highlight bevel, 5 = cliff overhang shadow,
//           6 = back terrace lit, 7 = back terrace dark,
//           8 = pit floor / obsidian plate, 9 = deep crack trough / magma vein.
bool crater_eval_detail(
	vec2 p,
	vec2 px,
	float seed_offset,
	out int layer_id,
	out float glow_energy,
	out float crack_dist_norm
) {
	layer_id = 0;
	glow_energy = 0.0;
	crack_dist_norm = 1.0;

	float r = length(p);
	float angle = atan(p.y, p.x);
	float ang_norm = (angle + PI) / TAU;

	// Outer jagged rim radius (directional boulders + fine rock grit).
	float sector = floor(ang_norm * 24.0);
	float rim_jag = (pvfx_hash21(vec2(sector, 2.3 + seed_offset)) - 0.5) * 0.12
		+ crater_zigzag_noise(ang_norm * 14.0, 5.1 + seed_offset) * 0.08;
	float grit = (pvfx_hash21(px + vec2(seed_offset * 3.1, seed_offset * 1.7)) - 0.5) * 0.035;
	float rim_outer_r = 0.80 + rim_jag + grit;
	float rim_inner_r = 0.66 + rim_jag * 0.85 + grit;

	// 2.5D recessed pit shifted slightly down so upper back cliff wall & terraces are exposed.
	vec2 p_pit = p - vec2(0.0, 0.07);
	float r_pit = length(p_pit);
	float pit_ang = atan(p_pit.y, p_pit.x);
	float pit_jag = crater_zigzag_noise((pit_ang + PI) / TAU * 12.0, 9.4 + seed_offset) * 0.09
		+ crater_zigzag_noise((pit_ang + PI) / TAU * 28.0, 15.8 + seed_offset) * 0.04;
	float pit_wall_r = 0.58 + pit_jag + grit * 0.8;

	// Outer ejecta scorch rays & scattered pixel rubble chunks (r = 0.78..0.99).
	if (r > rim_outer_r) {
		if (r > 0.99) {
			return false;
		}
		float streak_h = pvfx_hash21(vec2(floor(ang_norm * 36.0), 14.7 + seed_offset));
		float ray_reach = rim_outer_r + streak_h * 0.19;
		float dust_n = pvfx_hash21(floor(px * 0.5) + vec2(seed_offset * 2.3, 4.1));
		vec2 rock_cell = floor(px / 3.0);
		float rock_h = pvfx_hash21(rock_cell + vec2(seed_offset * 5.7, 19.3));
		vec2 rock_f = mod(px, 3.0);
		if (r < ray_reach && rock_h > 0.86 && rock_f.x < 2.0 && rock_f.y < 2.0) {
			layer_id = rock_f.y < 1.0 ? 2 : 3;
			return true;
		}
		if (r < ray_reach - 0.02 && dust_n > 0.42 + (r - rim_outer_r) * 2.8) {
			layer_id = 1;
			return true;
		}
		return false;
	}

	// Base 2.5D crater topology.
	if (r >= rim_inner_r) {
		// Raised jagged rim lip: brighter top/front-facing bevel vs darker back edge.
		float sun_bias = p.y * 0.45 + (pvfx_hash21(vec2(sector, 27.1 + seed_offset)) - 0.5) * 0.45;
		float inner_bevel = step(r, rim_inner_r + 0.045);
		layer_id = (inner_bevel > 0.5 && p.y < 0.0) ? 5 : (sun_bias > -0.05 ? 4 : 7);
	} else if (r_pit >= pit_wall_r * 0.62) {
		// Inner cliff wall: recessed upper back shows 2 stepped rock terraces + vertical striations.
		float stria = pvfx_hash21(vec2(floor((pit_ang + PI) / TAU * 40.0), 33.9 + seed_offset));
		if (p_pit.y < 0.06) {
			float terrace_edge = abs(r_pit - pit_wall_r * 0.81) < 0.032 ? 1.0 : 0.0;
			if (r_pit > pit_wall_r * 0.81) {
				layer_id = (terrace_edge > 0.5 || stria > 0.62) ? 6 : 7;
			} else {
				layer_id = (stria > 0.52) ? 6 : 7;
			}
		} else {
			// Viewer-facing front inner rim casts deep overhang shadow.
			layer_id = r_pit > pit_wall_r * 0.82 ? 5 : 8;
		}
	} else {
		layer_id = 8;
	}

	// 10 primary tapering hairline cracks + spiderweb sub-branches across wall & rim.
	float cracks = 0.0;
	float crack_heat = 0.0;
	for (int i = 0; i < 10; i++) {
		float fi = float(i);
		float s_off = seed_offset * 7.3;
		float base_a = -PI + (fi + 0.18 + pvfx_hash21(vec2(fi, 11.7 + s_off)) * 0.64) / 10.0 * TAU;
		float crack_len = 0.36 + pvfx_hash21(vec2(fi, 3.9 + s_off)) * 0.42;
		if (r_pit <= crack_len && r_pit >= 0.05) {
			float jag_c = crater_zigzag_noise(r_pit * (9.5 + fi * 0.35), fi * 13.3 + 2.1 + s_off) * 0.36;
			float jag_f = crater_zigzag_noise(r_pit * 24.0 + fi * 2.1, fi * 7.9 + 5.4 + s_off) * 0.14;
			float c_ang = base_a + jag_c + jag_f;

			float arc_d = crater_wrap_angle_diff(pit_ang, c_ang) * max(r_pit, 0.14);
			float t_len = clamp(r_pit / crack_len, 0.0, 1.0);
			float w_jit = 0.55 + pvfx_hash21(vec2(floor(r_pit * 28.0), fi * 5.7 + s_off)) * 0.90;
			float half_w = mix(0.024, 0.0045, t_len * t_len) * w_jit;
			if (step(arc_d, half_w) > 0.5) {
				cracks = 1.0;
				crack_heat = max(crack_heat, 1.0 - t_len * 0.68);
				crack_dist_norm = min(crack_dist_norm, t_len);
			}

			// Sharp forked spiderweb sub-branch.
			float has_b = step(0.32, pvfx_hash21(vec2(fi, 21.3 + s_off)));
			float b_start = 0.18 + pvfx_hash21(vec2(fi, 29.1 + s_off)) * 0.22;
			float b_len = b_start + 0.14 + pvfx_hash21(vec2(fi, 31.7 + s_off)) * 0.16;
			if (has_b > 0.5 && r_pit >= b_start && r_pit <= min(b_len, rim_outer_r - 0.03)) {
				float b_sign = pvfx_hash21(vec2(fi, 41.2 + s_off)) > 0.5 ? 1.0 : -1.0;
				float b_t = (r_pit - b_start) / max(b_len - b_start, 0.01);
				float b_ang = c_ang + b_sign * (0.16 + b_t * 0.52) + crater_zigzag_noise(r_pit * 26.0, fi * 17.1 + 8.3 + s_off) * 0.15;
				float b_arc = crater_wrap_angle_diff(pit_ang, b_ang) * max(r_pit, 0.14);
				float b_w = mix(0.013, 0.0038, b_t);
				if (step(b_arc, b_w) > 0.5) {
					cracks = 1.0;
					crack_heat = max(crack_heat, (1.0 - b_t) * 0.62);
					crack_dist_norm = min(crack_dist_norm, clamp(r_pit / max(rim_outer_r, 0.1), 0.0, 1.0));
				}
			}
		}
	}

	// Fractured dark obsidian crust islands floating over glowing molten magma core.
	float core_r = 0.24 + pit_jag * 0.55;
	if (r_pit < core_r) {
		float seam = crater_crust_seam(p_pit, seed_offset);
		float core_falloff = 1.0 - r_pit / max(core_r, 0.05);
		float seam_width = mix(0.07, 0.22, core_falloff);
		if (seam < seam_width) {
			layer_id = 9;
			glow_energy = max(glow_energy, 0.55 + core_falloff * 0.45);
			crack_dist_norm = min(crack_dist_norm, r_pit * 0.75);
		} else {
			// Dark volcanic crust island plate (cool top vs dark rim).
			layer_id = 8;
			if (seam < seam_width + 0.06) {
				glow_energy = max(glow_energy, 0.26 * core_falloff);
				crack_dist_norm = min(crack_dist_norm, r_pit * 0.9);
			}
		}
	}

	if (cracks > 0.5) {
		layer_id = 9;
		glow_energy = max(glow_energy, crack_heat);
	}
	return true;
}
