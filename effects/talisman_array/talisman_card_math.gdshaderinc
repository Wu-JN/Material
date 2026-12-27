// Shared procedural geometry & calligraphy math for falling/embedded Daoist talisman cards.
// Shared between talisman_card.gdshader (blend_mix) and talisman_card_light.gdshader (blend_add).

// Deterministic Daoist seal strokes for standard rain talisman (11x20 logical grid)
bool tc_rain_calligraphy(int ix, int iy, int w, int h, float card_seed) {
	int cx = w / 2;
	float h0 = pvfx_hash11(card_seed * 19.17 + 0.31);
	float h1 = pvfx_hash11(card_seed * 37.41 + 1.73);
	float h2 = pvfx_hash11(card_seed * 53.09 + 2.91);
	int variant = pvfx_imod(int(floor(h0 * 4.0)), 4);

	// 1) Header (fu-tou): rows 2..4
	if (iy == 2) {
		if (variant == 0 || variant == 2) {
			return (ix == cx || ix == cx - 2 || ix == cx + 2);
		}
		return (ix >= cx - 2 && ix <= cx + 2);
	}
	if (iy == 3) {
		return (ix >= cx - 1 && ix <= cx + 1) || ((variant == 1 || variant == 3) && (ix == cx - 3 || ix == cx + 3));
	}
	if (iy == 4) {
		return (ix == cx) || ((variant == 2) && (ix == cx - 2 || ix == cx + 2));
	}

	// 2) Body (fu-shen): vertical spine + deterministic cloud-seal crossbars/hooks
	if (iy >= 5 && iy <= h - 5) {
		if (ix == cx) {
			return true;
		}
		if (iy == 6 && (ix >= cx - 2 && ix <= cx + 2)) {
			return h1 > 0.25 || ix == cx - 1 || ix == cx + 1;
		}
		if (iy == 7 && (ix == cx - 2 && h0 > 0.35 || ix == cx + 2 && h2 > 0.35)) {
			return true;
		}
		if (iy == 9 && (ix >= cx - 2 && ix <= cx + 2)) {
			return true;
		}
		if (iy == 10 && ((ix == cx - 2 && h2 > 0.3) || (ix == cx + 2 && h1 > 0.3))) {
			return true;
		}
		if (iy == 12 && (ix >= cx - 1 && ix <= cx + 1)) {
			return true;
		}
		if (iy == 13 && (ix == cx - 2 || ix == cx + 2) && (h0 + h1 > 0.65)) {
			return true;
		}
		if (iy == 14 && (ix >= cx - 2 && ix <= cx + 2) && h2 > 0.35) {
			return true;
		}
	}

	// 3) Tail (fu-jiao): rows h-4 .. h-2
	if (iy == h - 4) {
		return (ix >= cx - 1 && ix <= cx + 1);
	}
	if (iy == h - 3) {
		return (ix == cx) || (ix == cx - 2 && variant != 3) || (ix == cx + 2 && variant != 1);
	}
	if (iy == h - 2) {
		return (ix == cx && variant >= 2) || ((ix == cx - 1 || ix == cx + 1) && variant < 2);
	}

	return false;
}

// Ornate commanding seal calligraphy for Giant Master Talisman (26x44 logical grid)
// Returns: 0 = paper, 1 = ink calligraphy/seal, 2 = gold inner highlight pixel
int tc_master_calligraphy(int ix, int iy, int w, int h, float card_seed) {
	int cx = w / 2;
	int dist_x = abs(ix - cx);
	float h0 = pvfx_hash11(card_seed * 23.7 + 0.57);

	// Ornate double inner frame (inset at 2px)
	bool on_frame_x = (ix == 2 || ix == w - 3) && (iy >= 2 && iy <= h - 3);
	bool on_frame_y = (iy == 2 || iy == h - 3) && (ix >= 2 && ix <= w - 3);
	if (on_frame_x || on_frame_y) {
		bool is_corner = (ix <= 3 || ix >= w - 4) && (iy <= 3 || iy >= h - 4);
		return is_corner ? 2 : 1;
	}

	// Header crown (Three-Pure fu-tou trident): rows 4..9
	if (iy == 4 && (dist_x == 0 || dist_x == 5)) { return 1; }
	if (iy == 5 && (dist_x <= 1 || dist_x == 4 || dist_x == 6)) { return 1; }
	if (iy == 6 && (dist_x <= 1 || dist_x == 5 || dist_x == 7)) { return 1; }
	if (iy == 7 && (dist_x <= 7)) {
		if (dist_x == 0) { return 2; }
		if (dist_x == 2 || dist_x == 3 || dist_x == 6) { return 0; }
		return 1;
	}
	if (iy == 8 && (dist_x <= 6 && dist_x != 3)) { return 1; }
	if (iy == 9 && (dist_x <= 1 || dist_x == 4)) { return 1; }

	// Bold central spine: rows 10..31
	if (iy >= 10 && iy <= 31) {
		// Upper horizontal wings (y = 11..13)
		if (iy == 11 && dist_x <= 7) { return (dist_x == 0) ? 2 : 1; }
		if (iy == 12 && (dist_x <= 1 || dist_x == 4 || dist_x == 7)) { return 1; }
		if (iy == 13 && (dist_x <= 1 || (dist_x >= 4 && dist_x <= 6))) { return 1; }

		// Commanding diamond spirit seal chamber (y = 15..23)
		if (iy >= 15 && iy <= 23) {
			int dy = abs(iy - 19);
			int rim = 7 - dy;
			if (dist_x == rim || dist_x == rim - 1) {
				return (dy == 0 || rim == 3) ? 2 : 1;
			}
			if (iy == 19 && dist_x <= 3) {
				return (dist_x == 0) ? 2 : 1;
			}
			if (dist_x <= 1 && dy <= 2) {
				return 1;
			}
		}

		// Lower cloud-seal hooks (y = 25..31)
		if (iy == 25 && dist_x <= 6) { return 1; }
		if (iy == 26 && (dist_x <= 1 || dist_x == 6)) { return 1; }
		if (iy == 27 && (dist_x <= 1 || (dist_x >= 3 && dist_x <= 6))) { return 1; }
		if (iy == 28 && (dist_x <= 1 || dist_x == 3)) { return 1; }
		if (iy == 29 && dist_x <= 5) {
			if (dist_x == 0 && h0 > 0.2) { return 2; }
			return 1;
		}
		if (iy == 30 && (dist_x <= 1 || dist_x == 5)) { return 1; }
		if (iy == 31 && (dist_x <= 1 || dist_x == 4 || dist_x == 5)) { return 1; }

		if (dist_x == 0) {
			return 1;
		}
	}

	// Square bottom cinnabar seal stamp (fa-yin chop): rows 34..39, cols cx-4 .. cx+4
	if (iy >= 34 && iy <= 39 && dist_x <= 4) {
		bool border = (iy == 34 || iy == 39 || dist_x == 4);
		if (border) { return 1; }
		bool cross = (dist_x == 0) || (iy == 36) || (iy == 37 && dist_x == 2);
		return cross ? 1 : 0;
	}

	return 0;
}

// Evaluates a talisman card pixel.
// Returns vec4(visible, ramp_t, light_mask, kind):
//   kind: 0=empty, 1=outline/embed/char, 2=paper, 3=calligraphy, 4=highlight/burn_ember
vec4 tc_eval_card(
	vec2 uv,
	vec2 card_px_size,
	float stepped_t,
	vec4 v_custom,
	vec4 v_meta,
	float noise_turbulence
) {
	float card_seed = v_custom.x;
	float flash_amount = clamp(v_custom.y, 0.0, 1.0);
	float dissolve = clamp(v_custom.z, 0.0, 1.0);
	float charge_glow = clamp(v_custom.w, 0.0, 1.5);

	float embed_clip = clamp(v_meta.x, 0.0, 1.0);
	float fall_stretch = max(v_meta.y, 0.0);
	bool is_master = v_meta.z > 0.5;
	float active_alpha = v_meta.w;

	if (active_alpha <= 0.01 || dissolve >= 0.999) {
		return vec4(0.0);
	}

	vec2 safe_size = max(card_px_size, vec2(4.0, 6.0));
	int w = int(round(safe_size.x));
	int h = int(round(safe_size.y));
	vec2 px = floor(uv * safe_size);
	int ix = int(px.x);
	int iy = int(px.y);

	if (ix < 0 || ix >= w || iy < 0 || iy >= h) {
		return vec4(0.0);
	}

	// Ground embed clip (stabbed into floor)
	float clip_y = 1.0 - embed_clip;
	if (uv.y > clip_y) {
		return vec4(0.0);
	}
	bool is_embed_rim = (embed_clip > 0.01) && (uv.y > clip_y - (1.0 / safe_size.y));

	// Top-to-bottom self-combustion dissolve
	bool is_burn_char = false;
	bool is_burn_ember = false;
	if (dissolve > 0.001) {
		float bn = pvfx_fbm3(vec2(px.x * 0.24, px.y * 0.16) + vec2(card_seed * 17.3, stepped_t * 0.65));
		float burn_field = uv.y - (dissolve * 1.32 - 0.16) + (bn - 0.5) * (0.28 + 0.18 * noise_turbulence);
		if (burn_field < 0.0) {
			return vec4(0.0);
		}
		if (burn_field < 0.08 && pvfx_dither_discard(burn_field / 0.08, px)) {
			return vec4(0.0);
		}
		is_burn_char = burn_field < 0.06;
		is_burn_ember = burn_field >= 0.06 && burn_field < 0.14;
	}

	// Hard 1px dark outer border & contact cut edge (stay crisp dark unless peak flash)
	if (ix == 0 || ix == w - 1 || iy == 0 || iy == h - 1 || is_embed_rim) {
		if (is_burn_ember) {
			return vec4(1.0, 0.28, 1.0, 4.0);
		}
		if (flash_amount > 0.78) {
			return vec4(1.0, 0.98, flash_amount, 4.0);
		}
		return vec4(1.0, 0.04, 0.0, 1.0);
	}

	// Base paper face with subtle top/left bevel highlight & right/bottom shade
	float paper_t = 0.66;
	if (ix == 1 || iy == 1) {
		paper_t = 0.78;
	} else if (ix == w - 2 || iy == h - 2) {
		paper_t = 0.52;
	}

	// Calligraphy evaluation
	int glyph = 0;
	if (is_master) {
		glyph = tc_master_calligraphy(ix, iy, w, h, card_seed);
	} else if (tc_rain_calligraphy(ix, iy, w, h, card_seed)) {
		glyph = 1;
	}

	// Apply burn overrides on surviving pixels
	if (is_burn_char) {
		return vec4(1.0, 0.04, 0.0, 1.0);
	}
	if (is_burn_ember) {
		return vec4(1.0, 0.28, 1.0, 4.0);
	}

	// Flowing calligraphy energy wave
	float wave_pos = fract(stepped_t * (is_master ? 0.95 : 1.35) + card_seed * 3.17);
	float dist_wave = abs(uv.y - wave_pos);
	dist_wave = min(dist_wave, 1.0 - dist_wave);
	float flow = smoothstep(0.24 + min(fall_stretch, 0.4) * 0.2, 0.0, dist_wave);

	if (glyph == 2) {
		// Gold inner studs / master core accents
		float charge_ramp = max(0.0, charge_glow - 0.35) * 0.85;
		float lm = clamp(0.18 + 0.30 * flow + charge_ramp + flash_amount * 0.85, 0.0, 1.0);
		float rt = (flash_amount > 0.42) ? 0.98 : 0.78;
		return vec4(1.0, rt, lm, 4.0);
	}

	if (glyph == 1) {
		// Deep cinnabar / high-contrast calligraphy strokes
		float stroke_t = is_master ? 0.22 : 0.20;
		if (charge_glow > 0.65 && flow > 0.58) {
			stroke_t = 0.78;
		} else if (charge_glow > 0.50 && flow > 0.72) {
			stroke_t = 0.52;
		}
		if (flash_amount > 0.42) {
			stroke_t = 0.98;
		}
		// Keep resting calligraphy crisp & dark; additive glow ramps cleanly on charge_glow > 0.5 or flash
		float charge_ramp = max(0.0, charge_glow - 0.50) * 1.15;
		float lm = clamp(0.28 * flow + charge_ramp + flash_amount * 0.85, 0.0, 1.0);
		return vec4(1.0, stroke_t, lm, 3.0);
	}

	// Paper pixel
	if (flash_amount > 0.36) {
		if (flash_amount > 0.62 || !pvfx_dither_discard(flash_amount, px)) {
			return vec4(1.0, 0.98, flash_amount * 0.85, 4.0);
		}
	}
	float paper_light = (charge_glow > 0.65) ? (charge_glow - 0.65) * 0.16 : 0.0;
	return vec4(1.0, paper_t, clamp(paper_light + flash_amount * 0.42, 0.0, 1.0), 2.0);
}
