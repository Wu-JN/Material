shader_type canvas_item;

// ColorLayer (Mix): sculpted volumetric pixel mushroom cloud, flaring funnel trunk
// with curved 2.5D cascading Wilson collars, and rolling ground Mach-stem skirt.
// shape_mode: 0 = trunk + curved collars, 1 = top-down cascading mushroom dome, 2 = base skirt.
#include "res://common/pixel_vfx.gdshaderinc"

uniform sampler2D color_ramp : filter_nearest, repeat_disable;
uniform int shape_mode : hint_range(0, 2) = 0;
uniform vec2 pixel_res = vec2(192.0, 170.0);
uniform float anim_time = 0.0;
uniform float fps_step : hint_range(4.0, 30.0) = 16.0;
uniform float rise_progress : hint_range(0.0, 1.0) = 1.0;
uniform float expand_progress : hint_range(0.0, 1.0) = 1.0;
uniform float cascade_progress : hint_range(0.0, 1.0) = 1.0;
uniform float collar_drop : hint_range(0.0, 1.0) = 0.0;
uniform float dissolve_progress : hint_range(0.0, 1.0) = 0.0;
uniform float beam_collapse : hint_range(0.0, 1.0) = 0.0;
uniform float scroll_speed = 2.6;
uniform float noise_turbulence : hint_range(0.0, 2.0) = 0.55;
uniform float heat_shift : hint_range(-1.0, 1.0) = 0.0;
uniform vec2 domain_offset = vec2(0.0, 0.0);
uniform float glow_intensity : hint_range(0.0, 6.0) = 2.2;

// Ridged volumetric puff domes for sculpted overlapping cloud billows.
float billow_puff(vec2 p) {
	float r1 = 1.0 - abs(pvfx_value_noise(p) * 2.0 - 1.0);
	float r2 = 1.0 - abs(pvfx_value_noise(p * 2.08 + vec2(3.7, -2.1)) * 2.0 - 1.0);
	return pow(clamp(r1, 0.0, 1.0), 0.85) * 0.62 + pow(clamp(r2, 0.0, 1.0), 0.90) * 0.38;
}

void fragment() {
	if (dissolve_progress >= 0.999) {
		discard;
	}
	vec2 res = max(pixel_res, vec2(8.0));
	vec2 snapped_uv = pvfx_snap_uv(UV, res);
	float step_t = pvfx_step_time(anim_time, max(fps_step, 1.0));
	float turb_amp = clamp(noise_turbulence, 0.05, 1.4);

	float raw_heat = 0.0;

	if (shape_mode == 0) {
		// Monumental hourglass/funnel updraft trunk + sweeping curved 2.5D Wilson collars.
		float y_from_bottom = 1.0 - snapped_uv.y;
		float cx = abs(snapped_uv.x - 0.5) * 2.0;

		float n = pvfx_fbm3(vec2(snapped_uv.x * 11.0, y_from_bottom * 6.0 - step_t * scroll_speed) + domain_offset);
		float n_edge = pvfx_value_noise(vec2(y_from_bottom * 10.0 - step_t * scroll_speed * 1.45, snapped_uv.x * 5.2) + domain_offset * 0.7);
		float stria = pvfx_value_noise(vec2(cx * 14.0, y_from_bottom * 4.8 - step_t * scroll_speed * 2.15) + domain_offset * 0.5);
		float n_top = pvfx_value_noise(vec2(snapped_uv.x * 14.0, step_t * 2.4) + domain_offset * 0.4);

		float arc_floor = 0.04 + (cx * cx) * 0.20 + (n_edge - 0.5) * 0.07 * (0.55 + turb_amp * 0.7);
		if (y_from_bottom < arc_floor) {
			discard;
		}
		float top_cap = rise_progress * (1.0 - dissolve_progress * 0.70);
		if (y_from_bottom > top_cap + (n_top - 0.5) * 0.07 * dissolve_progress) {
			discard;
		}

		// Graceful wide base -> muscular waist -> sweeping upper funnel merging into dome throat.
		float base_flare = 0.20 * pow(clamp(1.0 - y_from_bottom * 3.0, 0.0, 1.0), 2.0);
		float top_flare = 0.22 * pow(clamp((y_from_bottom - 0.56) / 0.44, 0.0, 1.0), 1.85);
		float half_width = clamp(0.24 + base_flare + top_flare, 0.22, 0.54);
		float width_now = half_width * mix(1.0, 0.78, beam_collapse * 0.65) * mix(1.0, 0.36, dissolve_progress);

		float dist_norm = cx / max(width_now + (n_edge - 0.5) * turb_amp * 0.24, 0.08);
		float cyl_profile = clamp(1.0 - dist_norm * dist_norm, 0.0, 1.0);
		float stem_heat = cyl_profile * 0.72 + (stria - 0.35) * 0.34 + n * 0.26 - 0.14;
		// Dark smoky flanks give crisp 3D cylinder read.
		if (dist_norm > 0.78 && dist_norm <= 1.05) {
			stem_heat -= 0.26;
		}
		float core_w = mix(0.16, 0.0, clamp(beam_collapse * 1.15, 0.0, 1.0));
		stem_heat += step(cx, core_w) * (1.0 - beam_collapse) * 0.42;
		stem_heat -= beam_collapse * 0.14;
		raw_heat = dist_norm <= 1.04 ? stem_heat : -1.0;

		// Primary curved 2.5D cascading Wilson condensation collar.
		float c_y = mix(0.80, 0.54, collar_drop) + dissolve_progress * 0.05;
		float c_rad = mix(0.42, 0.78, collar_drop) + dissolve_progress * 0.12;
		float curve_drop = (1.0 - min(cx * cx / max(c_rad * c_rad, 0.08), 1.0)) * 0.048;
		float arc_dy = (y_from_bottom - (c_y - curve_drop)) / (0.054 + collar_drop * 0.016);
		float c_r = length(vec2(cx / max(c_rad, 0.12), arc_dy));
		float c_puff = billow_puff(vec2(snapped_uv.x * 13.0 - sign(snapped_uv.x - 0.5) * step_t * 1.4, y_from_bottom * 9.0) + domain_offset * 0.8);
		float c_cut = c_r - (c_puff - 0.52) * 0.30 * (0.55 + turb_amp * 0.75);
		float c_mask = step(c_cut, 0.94) * step(0.28, y_from_bottom) * step(y_from_bottom, top_cap);
		if (c_mask > 0.5) {
			float top_lit = smoothstep(-0.85, 0.65, arc_dy);
			float c_heat = mix(0.24, 0.76, top_lit) + (c_puff - 0.48) * 0.24 - dissolve_progress * 0.26;
			if (c_cut > 0.82) {
				c_heat -= 0.28;
			}
			// Collar wraps in front of the trunk edges, leaving the hottest inner core glowing through.
			if (dist_norm > 0.58 || arc_dy < 0.05) {
				raw_heat = max(raw_heat, c_heat);
			}
		}

		// Secondary delicate lower vapor ring echoing outward.
		float c2_y = c_y - 0.14;
		float c2_rad = c_rad * 1.16;
		float c2_arc = (1.0 - min(cx * cx / max(c2_rad * c2_rad, 0.08), 1.0)) * 0.042;
		float c2_dy = (y_from_bottom - (c2_y - c2_arc)) / 0.036;
		float c2_r = length(vec2(cx / max(c2_rad, 0.16), c2_dy));
		float c2_cut = c2_r - (c_puff - 0.52) * 0.24;
		float c2_fade = clamp(collar_drop * 1.5, 0.0, 1.0) * (1.0 - dissolve_progress * 1.15);
		if (c2_fade > 0.15 && c2_cut < 0.90 && y_from_bottom > 0.22 && y_from_bottom < top_cap && dist_norm > 0.72) {
			raw_heat = max(raw_heat, 0.34 + (c_puff - 0.45) * 0.20 - (1.0 - c2_fade) * 0.22);
		}

		if (raw_heat < 0.0) {
			discard;
		}
		raw_heat += (1.0 - y_from_bottom) * 0.08 * step(dist_norm, 1.0);
		raw_heat -= step(top_cap - 0.12, y_from_bottom) * 0.22;

		float clump_n = floor(n * 5.0) / 5.0;
		if (dissolve_progress > 0.01 && (clump_n * 0.72 + (1.0 - min(cx, 1.0)) * 0.28) < dissolve_progress * 1.10) {
			discard;
		}
	} else if (shape_mode == 1) {
		// Sculpted toroidal mushroom dome with unmistakable TOP-DOWN cascading bloom.
		float aspect = res.x / res.y;
		vec2 p = vec2((snapped_uv.x - 0.5) * 2.0 * aspect, (snapped_uv.y - 0.5) * 2.0);
		vec2 sp = p / max(expand_progress, 0.15);

		// Gate & unfurl strictly from upper summit downward.
		float top_to_bot = clamp((sp.y + 0.88) / 1.62, 0.0, 1.0);
		float tier_open = clamp((cascade_progress * 1.48 - top_to_bot * 0.82) / 0.44, 0.0, 1.0);
		if (tier_open <= 0.02) {
			discard;
		}
		float tier_ease = 1.0 - pow(1.0 - tier_open, 2.0);
		float lobe_spread = mix(0.28, 1.0, tier_ease);
		float curl_drop = mix(-0.24, 0.0, tier_open);
		vec2 tp = vec2(sp.x / lobe_spread, sp.y - curl_drop);

		float swirl_x = tp.x * 2.4 - sign(tp.x) * step_t * scroll_speed * 0.24;
		float swirl_y = tp.y * 2.6 + step_t * scroll_speed * (0.42 - min(abs(tp.x), 1.4) * 0.22);
		vec2 puff_uv = vec2(swirl_x, swirl_y) + domain_offset;
		float b_c = billow_puff(puff_uv);
		float b_dx = billow_puff(puff_uv + vec2(0.18, 0.0));
		float b_dy = billow_puff(puff_uv + vec2(0.0, 0.18));
		float cauli_n = pvfx_fbm3(puff_uv * 0.92 + vec2(2.1, -1.3));

		// Iconic multi-tier toroidal silhouette (high crown + plump shoulders + drooping rim + curled rolls).
		float ax = abs(tp.x);
		float d_crown = length(vec2(tp.x * 0.92, tp.y + 0.26)) - 0.56;
		float d_sh = length(vec2(ax - 0.56, tp.y + 0.14)) - 0.45;
		float d_rim = length(vec2((ax - 1.02) * 0.92, (tp.y - 0.09) * 1.08)) - 0.42;
		float d_roll = length(vec2(ax - 0.64, tp.y - 0.36)) - 0.33;
		float d_tip = length(vec2((ax - 1.38) * 1.05, tp.y - 0.22)) - 0.25;

		float d = pvfx_smin(d_crown, d_sh, 0.20);
		d = pvfx_smin(d, d_rim, 0.22);
		d = pvfx_smin(d, d_roll, 0.18);
		d = pvfx_smin(d, d_tip, 0.18);

		// Concave recessed throat arch underneath where stem plugs in.
		float skirt_cut = tp.y - (0.60 - 0.14 * exp(-ax * 2.2) + 0.08 * clamp(ax - 1.0, 0.0, 1.0));
		d = max(d, skirt_cut * 0.80);

		float bumpy_d = d - ((b_c - 0.50) * 0.42 + (cauli_n - 0.46) * 0.14) * (0.55 + turb_amp * 0.92);
		if (bumpy_d > 0.06 || abs(snapped_uv.x - 0.5) > 0.49 || abs(snapped_uv.y - 0.5) > 0.49) {
			discard;
		}

		// Volumetric directional puff lighting: illuminated from blast throat below, cool smoke above.
		float puff_light = clamp((b_dy - b_c) * 2.4 - sign(tp.x) * (b_dx - b_c) * 0.85 + 0.50, 0.0, 1.0);
		float inside = clamp(-bumpy_d * 1.65, 0.0, 1.0);
		float throat_glow = clamp(1.0 - length(vec2(tp.x * 1.25, (tp.y - 0.30) * 1.35)) * 1.08, 0.0, 1.0);
		float outer_cool = clamp((ax - 0.62) * 0.32, 0.0, 0.32) + clamp((-tp.y - 0.28) * 0.48, 0.0, 0.30);
		// Active downward-blooming cascade wavefront burns brightly.
		float wave_hot = clamp((0.62 - tier_open) * 1.65, 0.0, 1.0) * 0.28 * step(0.02, 1.0 - cascade_progress * 0.95);

		raw_heat = inside * 0.42 + puff_light * 0.34 + (b_c - 0.36) * 0.42 + throat_glow * 0.54 + wave_hot - outer_cool - 0.10;
		// Crisp 1-2px dark smoke rim contour along upper/outer crown edges.
		if (bumpy_d > -0.055 && tp.y < 0.28) {
			raw_heat = min(raw_heat, 0.22);
		}

		float height_bias = (1.0 - snapped_uv.y) * 0.30;
		if (dissolve_progress > 0.01 && (cauli_n * 0.65 + height_bias) < dissolve_progress * 1.14) {
			discard;
		}
	} else {
		// 2.5D toroidal ground Mach-stem cloud skirt curling outward along +/-X.
		float aspect = res.x / res.y;
		vec2 p = vec2((snapped_uv.x - 0.5) * 2.0 * aspect, (snapped_uv.y - 0.5) * 2.0);
		float ax = abs(p.x);
		vec2 sp = vec2(p.x / max(expand_progress, 0.10), p.y);
		float side_dir = sign(sp.x);

		vec2 puff_uv = vec2(sp.x * 2.4 - side_dir * step_t * scroll_speed * 0.80, sp.y * 2.6 - step_t * 0.65) + domain_offset;
		float b_c = billow_puff(puff_uv);
		float b_dy = billow_puff(puff_uv + vec2(0.0, 0.18));
		float cloud_n = pvfx_fbm3(puff_uv * 0.95 + vec2(4.3, 1.9));

		float ground_arc = 0.72 - (ax * ax) * 0.036 + (cloud_n - 0.5) * 0.14 * (0.55 + turb_amp * 0.85);
		if (p.y > ground_arc || abs(snapped_uv.x - 0.5) > 0.485) {
			discard;
		}

		float d_c = length(vec2(sp.x * 0.76, sp.y - 0.18)) - 0.78;
		float d_m1 = length(vec2(abs(sp.x) - 1.18, sp.y - 0.22)) - 0.70;
		float d_m2 = length(vec2(abs(sp.x) - 2.18, sp.y - 0.30)) - 0.58;
		float d_tip = length(vec2(abs(sp.x) - 3.06, sp.y - 0.42)) - 0.42;
		float d = pvfx_smin(d_c, d_m1, 0.24);
		d = pvfx_smin(d, d_m2, 0.22);
		d = pvfx_smin(d, d_tip, 0.20);

		float bumpy_d = d - ((b_c - 0.50) * 0.44 + (cloud_n - 0.46) * 0.22) * (0.55 + turb_amp * 0.85);
		if (bumpy_d > 0.06) {
			discard;
		}

		float puff_light = clamp((b_dy - b_c) * 2.2 + 0.52, 0.0, 1.0);
		float inside = clamp(-bumpy_d * 1.45, 0.0, 1.0);
		float seam_hot = clamp(1.0 - length(vec2(sp.x * 0.65, (sp.y - 0.46) * 1.35)) * 1.08, 0.0, 1.0);
		float wing_fade = clamp((ax - 2.45) * 0.36, 0.0, 0.54);
		raw_heat = inside * 0.42 + puff_light * 0.26 + (b_c - 0.36) * 0.42 + seam_hot * 0.42 - wing_fade - 0.12;
		if (bumpy_d > -0.055 && p.y < 0.35) {
			raw_heat = min(raw_heat, 0.22);
		}

		float clump_d = floor(cloud_n * 5.0) / 5.0;
		if (dissolve_progress > 0.01 && (clump_d * 0.72 + (1.0 - min(ax / aspect, 1.0)) * 0.28) < dissolve_progress * 1.12) {
			discard;
		}
	}

	float cooled = raw_heat + heat_shift - dissolve_progress * 0.78;
	if (cooled < 0.08) {
		discard;
	}
	float tail_alpha = clamp((1.0 - dissolve_progress) * 3.0, 0.0, 1.0);
	if (dissolve_progress > 0.65 && pvfx_dither_discard(tail_alpha, FRAGCOORD.xy)) {
		discard;
	}

	float quantized = floor(clamp(cooled, 0.0, 0.999) * 5.0) / 5.0;
	vec3 col = pvfx_sample_ramp(color_ramp, quantized, 5);
	float top_boost = quantized >= 0.79 ? min(1.0 + max(glow_intensity - 1.0, 0.0) * 0.20, 1.24) : 1.0;
	COLOR = vec4(col * top_boost, 1.0);
}
