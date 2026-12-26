shader_type canvas_item;
render_mode blend_add;

// LightLayer (Add): refined arcane pixel magic circles, shockwave ring & singularity star.
// pattern_mode: 0 = magic circle (3x3 pixel glyph runes + vertex diamonds),
//               1 = thin pressure ring + radial energy streaks,
//               2 = white-hot singularity star.
#include "res://common/pixel_vfx.gdshaderinc"

uniform sampler2D color_ramp : filter_nearest, repeat_disable;
uniform int pattern_mode : hint_range(0, 2) = 0;
uniform float pixel_res : hint_range(16.0, 384.0) = 128.0;
uniform float anim_time = 0.0;
uniform float unfurl_progress : hint_range(0.0, 1.0) = 1.0;
uniform float collapse_progress : hint_range(0.0, 1.0) = 0.0;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;

uniform float ring_radius : hint_range(0.0, 1.0) = 0.45;
uniform float ring_width : hint_range(0.01, 0.35) = 0.07;
uniform int tick_count : hint_range(4, 64) = 24;
uniform int polygon_sides : hint_range(3, 12) = 6;
uniform float pulse_speed = 5.0;
uniform float seed_offset = 0.0;

uniform float glow_intensity : hint_range(0.0, 6.0) = 2.0;
uniform float light_strength : hint_range(0.0, 4.0) = 0.62;
uniform float layer_hdr_mult : hint_range(0.1, 4.0) = 1.0;

// Extension slot: replace procedural rune graphic with custom monochrome pixel mask.
uniform bool use_custom_mask = false;
uniform sampler2D custom_mask_tex : filter_nearest, repeat_disable, hint_default_white;

float mc_polygon_sdf(vec2 p, float radius, int sides, float rot) {
	float angle = atan(p.y, p.x) + rot;
	float sector = TAU / float(max(sides, 3));
	float d = cos(floor(0.5 + angle / sector) * sector - angle) * length(p);
	return d - radius;
}

float mc_band_mask(float dist, float target, float half_w) {
	return step(abs(dist - target), half_w);
}

// 3x3 miniature pixel glyph stroke rune inside an angular sector band.
float mc_pixel_rune(float norm_a, float cr, float r_min, float r_max, float sectors, float seed_val) {
	float in_band = step(r_min, cr) * step(cr, r_max);
	if (in_band < 0.5) {
		return 0.0;
	}
	float sec = floor(norm_a * sectors);
	float u = fract(norm_a * sectors);
	float v = (cr - r_min) / max(r_max - r_min, 0.001);
	if (u < 0.14 || u > 0.86 || v < 0.12 || v > 0.88) {
		return 0.0;
	}
	float gu = floor(((u - 0.14) / 0.72) * 3.0);
	float gv = floor(((v - 0.12) / 0.76) * 3.0);
	float h = pvfx_hash21(vec2(sec * 7.3 + gu, gv * 11.1 + seed_val));
	// Center spine keeps glyphs connected like carved arcane runes.
	float spine = step(abs(gu - 1.0), 0.1) * step(0.28, pvfx_hash21(vec2(sec, seed_val + 4.3)));
	return max(step(0.52, h), spine * step(0.45, h));
}

void fragment() {
	if (dissolve_progress >= 0.999) {
		discard;
	}
	float res = max(pixel_res, 16.0);
	vec2 snapped_uv = pvfx_snap_uv(UV, vec2(res));
	vec2 p = snapped_uv * 2.0 - 1.0;
	float r = length(p);
	float angle = atan(p.y, p.x);

	vec3 col_outer = pvfx_sample_ramp(color_ramp, 0.34, 5);
	vec3 col_inner = pvfx_sample_ramp(color_ramp, 0.68, 5);
	vec3 col_hot = pvfx_sample_ramp(color_ramp, 0.96, 5);
	float gain = max(glow_intensity, 0.4) * light_strength * layer_hdr_mult;

	if (pattern_mode == 2) {
		// Singularity star: crisp diamond + razor cross + palette-tinted white core.
		float pulse = 0.88 + 0.12 * sin(pvfx_step_time(anim_time, 16.0) * 38.0);
		float core = step(r, 0.22 * pulse);
		float cross_h = step(abs(p.y), 0.055) * step(abs(p.x), 0.94 * pulse);
		float cross_v = step(abs(p.x), 0.055) * step(abs(p.y), 0.94 * pulse);
		float diag = step(abs(abs(p.x) - abs(p.y)), 0.05) * step(r, 0.56 * pulse);
		float diamond = step(abs(p.x) + abs(p.y), 0.38 * pulse);
		float mask = max(max(core, diamond), max(diag, max(cross_h, cross_v)));
		if (mask < 0.5) {
			discard;
		}
		float hot_core = max(core, step(abs(p.x) + abs(p.y), 0.20));
		vec3 star_col = mix(col_inner, mix(col_hot, vec3(1.0), 0.55), hot_core);
		COLOR = vec4(star_col * max(glow_intensity, 1.0) * light_strength * layer_hdr_mult, 1.0);
	} else if (pattern_mode == 1) {
		// Crisp thin leading pressure ring + broken radial speed streaks (seamless unit-circle noise).
		float step_t = pvfx_step_time(anim_time, 16.0);
		float norm_a = (angle + PI) / TAU;
		vec2 dir = vec2(cos(angle), sin(angle));
		float coarse_jag = (pvfx_value_noise(dir * 5.2 + vec2(floor(step_t * 8.0) * 1.7, seed_offset)) - 0.5) * 0.06;
		float fine_jag = (pvfx_value_noise(dir * 12.5 + vec2(floor(ring_radius * 28.0) * 0.9, seed_offset + 9.3)) - 0.5) * 0.032;
		float jitter = coarse_jag + fine_jag;

		float lead_band = mc_band_mask(r + jitter, ring_radius, ring_width * 0.32);
		float echo_band = mc_band_mask(r - jitter * 0.6, max(ring_radius - ring_width * 1.35, 0.0), ring_width * 0.16);
		float streak_phase = abs(fract(norm_a * 28.0) - 0.5);
		int streak_sec = pvfx_imod(int(floor(norm_a * 28.0)), 28);
		float streak_keep = step(0.60, pvfx_hash21(vec2(float(streak_sec), floor(step_t * 12.0) + 2.1 + seed_offset)));
		float streaks = step(streak_phase, 0.08) * streak_keep * step(max(ring_radius - ring_width * 2.2, 0.0), r) * step(r, ring_radius - ring_width * 0.35);

		float gap_hash = pvfx_value_noise(dir * 6.5 + vec2(floor(step_t * 10.0) * 0.7, seed_offset + 4.1));
		float sector_gap = step(dissolve_progress * 0.78, gap_hash);
		float notch = step(dissolve_progress * 0.90, pvfx_hash21(floor(snapped_uv * res * 0.5) + vec2(seed_offset, seed_offset * 0.37)) * 0.85 + 0.15);
		if (max(max(lead_band, echo_band), streaks) * notch * sector_gap < 0.5 || r > 0.99) {
			discard;
		}
		vec3 wave_col = lead_band > 0.5
			? mix(col_inner, col_hot, step(abs(r + jitter - ring_radius), ring_width * 0.14))
			: col_outer;
		COLOR = vec4(wave_col * gain, 1.0);
	} else {
		// High-precision multi-layer arcane magic circle.
		float collapse_scale = max(1.0 - collapse_progress * 0.84, 0.16);
		vec2 cp = p / collapse_scale;
		float cr = length(cp);
		float ca = atan(cp.y, cp.x);
		float norm_a = (ca + PI) / TAU;
		if (cr > 0.98) {
			discard;
		}

		float draw_mask = 0.0;
		float hot_mask = 0.0;
		if (use_custom_mask) {
			vec2 mask_uv = cp * 0.5 + 0.5;
			if (mask_uv.x < 0.0 || mask_uv.x > 1.0 || mask_uv.y < 0.0 || mask_uv.y > 1.0) {
				discard;
			}
			vec4 tex_c = texture(custom_mask_tex, mask_uv);
			float tex_val = dot(tex_c.rgb, vec3(0.299, 0.587, 0.114)) * tex_c.a;
			draw_mask = step(0.45, tex_val);
			hot_mask = step(0.78, tex_val);
		} else {
			// Thinner, crisp concentric arcane rings.
			float ring_outer = mc_band_mask(cr, 0.93, 0.017);
			float ring_sub = mc_band_mask(cr, 0.82, 0.013);
			float ring_mid = mc_band_mask(cr, 0.62, 0.016);
			float ring_in = mc_band_mask(cr, 0.37, 0.013);
			float ring_core = mc_band_mask(cr, 0.15, 0.014);

			// Delicate outer compass ticks + inner micro-ticks.
			float tick_phase = abs(fract(norm_a * float(max(tick_count, 4))) - 0.5);
			float ticks = step(tick_phase, 0.06) * step(0.82, cr) * step(cr, 0.93);
			float inner_tick = step(abs(fract(norm_a * 16.0) - 0.5), 0.05) * step(0.37, cr) * step(cr, 0.44);

			// 2-tier procedural 3x3 pixel glyph runes.
			float outer_runes = mc_pixel_rune(norm_a, cr, 0.65, 0.79, 28.0, 3.7 + seed_offset);
			float inner_runes = mc_pixel_rune(norm_a, cr, 0.46, 0.57, 16.0, 19.3 + seed_offset);

			// Razor double nested star-polygons.
			float sides_f = float(max(polygon_sides, 3));
			float poly_a = abs(mc_polygon_sdf(cp, 0.59, polygon_sides, 0.0));
			float poly_b = abs(mc_polygon_sdf(cp, 0.59, polygon_sides, PI / sides_f));
			float hexagram = max(step(poly_a, 0.015), step(poly_b, 0.015));

			// Luminous diamond corner nodes at star vertices.
			float v_sec = TAU / sides_f;
			float v_ang_a = floor((ca + v_sec * 0.5) / v_sec) * v_sec;
			float v_ang_b = v_ang_a + v_sec * 0.5;
			vec2 va = vec2(cos(v_ang_a), sin(v_ang_a)) * 0.61;
			vec2 vb = vec2(cos(v_ang_b), sin(v_ang_b)) * 0.61;
			float v_node_a = step(abs(cp.x - va.x) + abs(cp.y - va.y), 0.065);
			float v_node_b = step(abs(cp.x - vb.x) + abs(cp.y - vb.y), 0.052);
			float v_nodes = max(v_node_a, v_node_b);

			float spokes = step(abs(fract(norm_a * sides_f) - 0.5), 0.020) * step(0.15, cr) * step(cr, 0.62);

			draw_mask = max(max(ring_outer, ring_sub), max(ring_mid, max(ring_in, ring_core)));
			draw_mask = max(draw_mask, max(max(ticks, inner_tick), max(outer_runes, inner_runes)));
			draw_mask = max(draw_mask, max(hexagram, max(v_nodes, spokes)));
			hot_mask = max(max(ring_core, v_nodes), max(hexagram * step(cr, 0.50), inner_runes * 0.72));
		}

		float unfurl_gate = step(cr, max(unfurl_progress * 1.04, 0.01));
		float dither = pvfx_hash21(floor(snapped_uv * res * 0.5) + vec2(seed_offset, seed_offset * 0.37));
		float dissolve_gate = step(dissolve_progress, dither * 0.92 + 0.04);
		if (draw_mask < 0.5 || unfurl_gate < 0.5 || dissolve_gate < 0.5) {
			discard;
		}

		float step_t = pvfx_step_time(anim_time, 16.0);
		float pulse = 0.84 + 0.22 * floor((0.5 + 0.5 * sin(step_t * pulse_speed - cr * 8.0)) * 3.0) / 3.0;
		float collapse_flare = 1.0 + collapse_progress * 1.15;
		vec3 base_col = mix(col_outer, col_inner, step(cr, 0.74));
		base_col = mix(base_col, col_hot, max(step(0.65, hot_mask), step(0.68, collapse_progress)));
		COLOR = vec4(base_col * pulse * gain * collapse_flare, 1.0);
	}
}
