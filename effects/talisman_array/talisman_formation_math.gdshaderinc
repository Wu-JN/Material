// Shared procedural geometry math for the 2.5D Daoist Talisman Array ground formation.
// Both Color (blend_mix) and Light (blend_add) shaders share this exact evaluation
// so glowing veins, wavefront, and burn rims align 1:1 on the logical pixel grid.

vec2 tf_rot2(vec2 p, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec2(p.x * c - p.y * s, p.x * s + p.y * c);
}

// 3-bit Bagua trigram mask (bit0 = inner line, bit1 = middle line, bit2 = outer line; 1=Yang solid, 0=Yin split)
int tf_bagua_bits(int idx) {
	int m = pvfx_imod(idx, 8);
	if (m == 0) { return 7; } // Qian  111
	if (m == 1) { return 6; } // Dui   110
	if (m == 2) { return 5; } // Li    101
	if (m == 3) { return 4; } // Zhen  100
	if (m == 4) { return 3; } // Xun   011
	if (m == 5) { return 2; } // Kan   010
	if (m == 6) { return 1; } // Gen   001
	return 0;                 // Kun   000
}

// Structured 5x5 pseudo-seal-script (zhuanwen) glyph generator.
// Produces crisp balanced strokes (vertical spine, horizontal caps, hooks, enclosures) with zero speckle noise.
bool tf_seal_glyph(int gx, int gy, int cell_id, float seed_offset) {
	if (gx < 0 || gx > 4 || gy < 0 || gy > 4) {
		return false;
	}
	float cid = float(pvfx_imod(cell_id, 16));
	float h0 = pvfx_hash11(cid * 1.73 + seed_offset * 11.31 + 0.17);
	float h1 = pvfx_hash11(cid * 3.19 + seed_offset * 7.43 + 1.53);
	float h2 = pvfx_hash11(cid * 5.07 + seed_offset * 13.7 + 2.89);
	float h3 = pvfx_hash11(cid * 7.61 + seed_offset * 5.11 + 4.13);
	int archetype = pvfx_imod(int(floor(h0 * 4.0)) + cell_id, 4);

	// Outer vertical pillars or central spine
	bool spine = (gx == 2) && (gy >= 0 && gy <= 4);
	bool sides = (gx == 0 || gx == 4);
	bool top_bar = (gy == 0);
	bool mid_bar = (gy == 2);
	bool bot_bar = (gy == 4);

	if (archetype == 0) {
		// Enclosure + central pillar + cap
		if (sides && gy >= 1 && gy <= 3) { return true; }
		if (top_bar && gx >= 1 && gx <= 3) { return true; }
		if (spine && gy >= 1 && gy <= 4) { return true; }
		if (mid_bar && (gx == 1 || gx == 3)) { return h1 > 0.35; }
		if (bot_bar && (gx == 0 || gx == 4)) { return h2 > 0.40; }
		return false;
	} else if (archetype == 1) {
		// Classic Daoist triple-bar / cross seal
		if (spine) { return true; }
		if (top_bar && gx >= 0 && gx <= 4) { return h1 > 0.15 || (gx >= 1 && gx <= 3); }
		if (mid_bar && gx >= 1 && gx <= 3) { return true; }
		if (bot_bar && gx >= 0 && gx <= 4) { return h2 > 0.25 || (gx >= 1 && gx <= 3); }
		if (gy == 1 && (gx == 0 || gx == 4)) { return h3 > 0.45; }
		if (gy == 3 && (gx == 0 || gx == 4)) { return h1 <= 0.55; }
		return false;
	} else if (archetype == 2) {
		// Square seal frame with asymmetric hook inner
		if (gy == 0 && gx >= 0 && gx <= 4) { return true; }
		if (gy == 4 && (gx == 0 || gx == 4 || (gx == 2 && h2 > 0.35))) { return true; }
		if (sides && gy >= 0 && gy <= 3) { return true; }
		if (gy == 2 && gx == 2) { return true; }
		if (gy == 2 && (gx == 1 && h1 > 0.40 || gx == 3 && h3 > 0.40)) { return true; }
		if (gy == 3 && gx == 2) { return true; }
		return false;
	} else {
		// Forked crown / twin-pillar rune
		if (gx == 1 || gx == 3) {
			if (gy >= 1 && gy <= 3) { return true; }
		}
		if (gy == 0 && (gx == 0 || gx == 2 || gx == 4)) { return true; }
		if (gy == 2 && gx == 2) { return true; }
		if (gy == 4 && gx >= 1 && gx <= 3) { return true; }
		if (gy == 1 && gx == 2 && h1 > 0.42) { return true; }
		if (gy == 3 && (gx == 0 || gx == 4) && h2 > 0.38) { return true; }
		return false;
	}
}

// Evaluates formation pixel at snapped circle coordinates p in [-104..104]^2.
// Returns vec4(visible, ramp_t, light_mask, kind):
//   kind: 0=empty, 1=dark ink border, 2=rune/ring body, 3=wavefront/hot highlight, 4=burn rim
vec4 tf_eval_formation(
	vec2 p,
	vec2 frag_px,
	float stepped_t,
	float seed_offset,
	float unfold_progress,
	float dissolve_progress,
	float charge_boost,
	float noise_turbulence
) {
	if (unfold_progress <= 0.001 || dissolve_progress >= 0.999) {
		return vec4(0.0);
	}

	float r = length(p);
	float max_r = unfold_progress * 94.0;
	if (r > max_r + 1.5) {
		return vec4(0.0);
	}

	vec2 dir = (r > 0.001) ? (p / r) : vec2(1.0, 0.0);

	// Seamless Cartesian + unit-dir noise (zero atan passed into noise)
	float wave_n = pvfx_fbm3(dir * 3.0 + vec2(seed_offset * 2.3, stepped_t * 0.45));
	float pulse_n = pvfx_fbm3(p * 0.036 + vec2(seed_offset * 1.7, -stepped_t * 0.38));

	// Edge-inward dissolve burn field
	bool is_burn_char = false;
	bool is_burn_ember = false;
	if (dissolve_progress > 0.001) {
		float bn_cart = pvfx_fbm3(p * 0.044 + vec2(seed_offset * 3.7, -seed_offset * 2.1) + vec2(stepped_t * 0.35, -stepped_t * 0.22));
		float bn_dir = pvfx_fbm3(dir * 3.2 + vec2(seed_offset * 1.9, stepped_t * 0.28));
		float burn_n = mix(bn_cart, bn_dir, 0.32 * clamp(noise_turbulence, 0.0, 1.5));
		float edge_dist = (96.0 - r) / 96.0;
		float burn_field = edge_dist - (dissolve_progress * 1.42 - 0.16) + (burn_n - 0.5) * (0.26 + 0.18 * noise_turbulence);
		if (burn_field < 0.0) {
			return vec4(0.0);
		}
		if (burn_field < 0.075 && pvfx_dither_discard(burn_field / 0.075, frag_px)) {
			return vec4(0.0);
		}
		is_burn_char = burn_field < 0.055;
		is_burn_ember = burn_field >= 0.055 && burn_field < 0.115;
	}

	// Leading 3px unfold wavefront arc
	if (unfold_progress < 0.996) {
		float wf_r = max_r - (wave_n - 0.5) * 1.8 * clamp(noise_turbulence, 0.0, 1.0);
		if (r >= wf_r - 3.0 && r <= wf_r + 0.6) {
			float wf_t = (r >= wf_r - 1.6) ? 0.94 : 0.76;
			float wf_light = (r >= wf_r - 2.0) ? 1.0 : 0.65;
			return vec4(1.0, wf_t, wf_light, 3.0);
		}
	}

	// Layer flags
	bool is_ink = false;
	bool is_rune = false;
	bool is_hot = false;
	float base_t = 0.30;
	float light_m = 0.0;

	// ---- OUTER CCW LAYER (r in [50, 93]) ----
	vec2 p_out = tf_rot2(p, -stepped_t * 0.28);
	// Periodic angle ONLY for exact integer sector folding (8, 16, 32)
	float a_out = fract(atan(p_out.y, p_out.x) / TAU + 1.0);

	// 1) r in [84, 92]: double 1px ring + 32 periodic calibration ticks
	if (r >= 82.8 && r <= 93.4) {
		bool ring_out = (r >= 90.1 && r <= 92.1);
		bool ring_in = (r >= 83.8 && r <= 85.8);
		bool backing = (r >= 82.6 && r < 83.8) || (r > 92.1 && r <= 93.4);

		float s32 = a_out * 32.0;
		int idx32 = pvfx_imod(int(floor(s32)), 32);
		float f32 = fract(s32);
		bool is_major = (pvfx_imod(idx32, 4) == 0);
		float tick_half = is_major ? 0.16 : 0.11;
		bool tick_r = is_major ? (r >= 84.6 && r <= 91.4) : (r >= 86.2 && r <= 89.8);
		bool tick = tick_r && (abs(f32 - 0.5) < tick_half);

		if (ring_out || ring_in) {
			is_rune = true;
			base_t = ring_out ? 0.58 : 0.38;
			light_m = max(light_m, ring_out ? 0.62 : 0.42);
		} else if (tick) {
			is_rune = true;
			base_t = is_major ? 0.76 : 0.36;
			is_hot = is_major;
			light_m = max(light_m, is_major ? 0.78 : 0.38);
		} else if (backing) {
			is_ink = true;
		}
	}

	// 2) r in [68, 83]: 8 Bagua Trigrams + framing rings + dividers
	if (r >= 67.6 && r <= 83.2) {
		if ((r >= 82.0 && r <= 83.0) || (r >= 67.8 && r <= 68.8)) {
			is_ink = true;
		}
		if (r >= 69.0 && r <= 82.0) {
			float s8 = a_out * 8.0;
			int tri_idx = pvfx_imod(int(floor(s8)), 8);
			float f8 = fract(s8);
			if (f8 < 0.036 || f8 > 0.964) {
				is_rune = true;
				base_t = 0.28;
				light_m = max(light_m, 0.32);
			} else {
				float ang_c8 = (float(tri_idx) + 0.5) * (TAU / 8.0);
				vec2 rad8 = vec2(cos(ang_c8), sin(ang_c8));
				vec2 tan8 = vec2(-rad8.y, rad8.x);
				float lr = dot(p_out, rad8);
				float lt = abs(dot(p_out, tan8));
				int bits = tf_bagua_bits(tri_idx);

				float line_radii[3] = float[](71.4, 75.5, 79.6);
				for (int bi = 0; bi < 3; bi++) {
					float d_lr = abs(lr - line_radii[bi]);
					bool is_yang = ((bits >> bi) & 1) == 1;
					float half_w = 10.6;
					float gap = 2.6;
					bool in_bar = (d_lr <= 1.15) && (lt <= half_w) && (is_yang || lt >= gap);
					bool in_ink = (d_lr <= 2.05) && (lt <= half_w + 1.0) && (is_yang || lt >= max(gap - 0.9, 0.0));
					if (in_bar) {
						is_rune = true;
						base_t = (bi == 2) ? 0.62 : 0.42;
						if (bi == 2 && is_yang) {
							is_hot = true;
						}
						light_m = max(light_m, (bi == 2) ? 0.72 : 0.52);
					} else if (in_ink) {
						is_ink = true;
					}
				}
			}
		}
	}

	// 3) r in [50, 67]: 16 periodic 5x5 pseudo-seal-script (zhuanwen) glyph cells
	if (r >= 49.8 && r <= 67.4) {
		if (r >= 66.0 && r <= 67.2) {
			is_rune = true;
			base_t = 0.56;
			light_m = max(light_m, 0.52);
		} else if (r >= 49.8 && r <= 51.2) {
			is_rune = true;
			base_t = 0.38;
			light_m = max(light_m, 0.45);
		} else {
			float s16 = a_out * 16.0;
			int cell_id = pvfx_imod(int(floor(s16)), 16);
			float f16 = fract(s16);
			if (f16 < 0.045 || f16 > 0.955) {
				is_ink = true;
			} else {
				float ang_c16 = (float(cell_id) + 0.5) * (TAU / 16.0);
				vec2 rad16 = vec2(cos(ang_c16), sin(ang_c16));
				vec2 tan16 = vec2(-rad16.y, rad16.x);
				float lr = dot(p_out, rad16);
				float lt = dot(p_out, tan16);
				// Map to discrete 5x5 glyph cell (approx 1.8px per glyph stroke)
				int gx = int(floor((lt + 4.8) / 1.92));
				int gy = int(floor((lr - 53.7) / 1.92));
				if (tf_seal_glyph(gx, gy, cell_id, seed_offset)) {
					is_rune = true;
					base_t = (pvfx_imod(cell_id, 2) == 0) ? 0.58 : 0.34;
					light_m = max(light_m, (pvfx_imod(cell_id, 2) == 0) ? 0.68 : 0.44);
				} else if (gx >= 0 && gx <= 4 && gy >= 0 && gy <= 4) {
					// Subtle backing plate pixel strictly under neighboring strokes? Keep negative space open!
					if (abs(lr - 58.5) < 4.9 && abs(lt) < 4.9 && (abs(lr - 58.5) > 4.2 || abs(lt) > 4.2)) {
						is_ink = true;
					}
				}
			}
		}
	}

	// ---- INNER CW LAYER (r in [0, 48]) ----
	vec2 p_in = tf_rot2(p, stepped_t * 0.52);

	// 4) r in [26, 48]: twin rotated-square octagram pure SDF + inner rings
	if (r >= 24.4 && r <= 48.0) {
		float d_sq1 = max(abs(p_in.x), abs(p_in.y)) - 31.5;
		vec2 p45 = tf_rot2(p_in, 0.78539816);
		float d_sq2 = max(abs(p45.x), abs(p45.y)) - 31.5;
		float d_oct = min(abs(d_sq1), abs(d_sq2));

		bool ring_oct = (r >= 44.8 && r <= 46.2) || (r >= 25.0 && r <= 26.4);
		if (d_oct <= 1.25) {
			is_rune = true;
			is_hot = true;
			base_t = 0.76;
			light_m = max(light_m, 0.85);
		} else if (d_oct <= 2.25) {
			is_ink = true;
		} else if (ring_oct) {
			is_rune = true;
			base_t = (r > 35.0) ? 0.36 : 0.56;
			light_m = max(light_m, 0.54);
		} else if (abs(r - 30.8) <= 0.85) {
			is_ink = true;
		}
	}

	// 5) r in [0, 24]: 4 cardinal brackets + dashed inner circle + central anchor seal dot
	if (r <= 24.4) {
		vec2 ap = abs(p_in);
		// 4 cardinal L-brackets oriented toward axes
		float bx = max(ap.x - 19.0, ap.y - 6.5);
		float by = max(ap.y - 19.0, ap.x - 6.5);
		bool bracket_h = (abs(ap.x - 18.0) <= 1.1 && ap.y <= 5.5) || (ap.x >= 13.5 && ap.x <= 18.5 && abs(ap.y - 5.5) <= 1.1);
		bool bracket_v = (abs(ap.y - 18.0) <= 1.1 && ap.x <= 5.5) || (ap.y >= 13.5 && ap.y <= 18.5 && abs(ap.x - 5.5) <= 1.1);
		bool bracket_ink = ((bx <= 0.9 && bx >= -1.8) || (by <= 0.9 && by >= -1.8)) && (r >= 12.2 && r <= 21.0);

		float a_in = fract(atan(p_in.y, p_in.x) / TAU + 1.0);
		bool dash_ring = (r >= 10.6 && r <= 12.1) && (fract(a_in * 8.0) < 0.62);

		float d_core = max(ap.x, ap.y);
		if (d_core <= 2.6) {
			is_rune = true;
			is_hot = true;
			base_t = 0.94;
			light_m = max(light_m, 1.0);
		} else if (d_core <= 4.4 || r <= 5.6) {
			is_rune = true;
			base_t = (r <= 4.2) ? 0.60 : 0.30;
			light_m = max(light_m, 0.70);
		} else if (r <= 6.8) {
			is_ink = true;
		} else if (bracket_h || bracket_v) {
			is_rune = true;
			base_t = 0.58;
			light_m = max(light_m, 0.64);
		} else if (dash_ring) {
			is_rune = true;
			base_t = 0.36;
			light_m = max(light_m, 0.48);
		} else if (bracket_ink) {
			is_ink = true;
		}
	}

	if (!is_rune && !is_ink) {
		return vec4(0.0);
	}

	// Apply burn rim override on surviving pixels
	if (is_burn_char) {
		return vec4(1.0, 0.04, 0.15, 4.0);
	}
	if (is_burn_ember) {
		return vec4(1.0, 0.28, 1.0, 4.0);
	}

	if (is_rune) {
		// Subtle radial energy wave & charge escalation (Cartesian pulse, zero atan in noise)
		float radial_wave = 0.5 + 0.5 * sin(r * 0.18 - stepped_t * 6.0 + pulse_n * 2.2);
		float charge_shift = clamp(charge_boost, 0.0, 1.5) * 0.24;
		float final_t = clamp(base_t + charge_shift + (is_hot ? 0.08 : 0.0) * radial_wave, 0.22, 0.96);
		float final_light = clamp(light_m * (0.78 + 0.28 * radial_wave + charge_boost * 0.55), 0.0, 1.0);
		return vec4(1.0, final_t, final_light, is_hot ? 3.0 : 2.0);
	}

	// Crisp 1px dark ink outline / backing
	return vec4(1.0, 0.04, 0.0, 1.0);
}
