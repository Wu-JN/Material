// Shared seamless Cartesian fluffy cumulus mushroom cloud field.
// Caller shader must include "res://common/pixel_vfx.gdshaderinc" BEFORE this file.
// Guarantee: ZERO Worley rock fractures, ZERO polar atan(), ZERO sign(x), ZERO built-in clock.
// Note on isotropy: q.x in [-aspect..aspect] (1.0 = half height = 110px), q.y in [0..1] (1.0 = 220px).
// Scaling vertical deltas by 2.0 makes every puff_ball a TRUE round circle in screen pixels.

float cloud_puff_ball(vec2 p, vec2 c, float r) {
	return length(vec2(p.x - c.x, (p.y - c.y) * 2.0)) - r;
}

float cloud_puff_octave(vec2 p) {
	float ridge = 1.0 - abs(pvfx_value_noise(p) * 2.0 - 1.0);
	float soft_v = pvfx_value_noise(p * 0.92 + vec2(3.1, -1.7));
	return mix(smoothstep(0.08, 0.92, ridge), smoothstep(0.12, 0.88, soft_v), 0.50);
}

// Smooth multi-octave fluffy cloud billow heightfield (no jagged creases or Voronoi polygons).
float cloud_billow(vec2 p) {
	float b = cloud_puff_octave(p * 2.55) * 0.54;
	b += cloud_puff_octave(p * 5.15 + vec2(4.7, -2.3)) * 0.30;
	b += pvfx_value_noise(p * 10.2 + vec2(-3.1, 6.2)) * 0.16;
	return b;
}

// Continuous buoyant head elevation: violent initial launch that keeps lofting smoothly (never stops dead).
float cloud_head_y(float age) {
	float lift_fast = 1.0 - exp(-age * 5.6);
	float lift_slow = log(1.0 + age * 1.15) * 0.072;
	return clamp(0.24 + lift_fast * 0.51 + lift_slow, 0.24, 0.87);
}

// 2-tap phase-shifted toroidal vortex flow-map billow sampler.
// Uses only smooth C-infinity functions of q.x (q.x, q.x*q.x) for zero seam at UV.x = 0.5.
float cloud_billow_flow(vec2 q, float head_y, float flow_t, vec2 domain_offset) {
	float w_crown = smoothstep(head_y - 0.34, head_y - 0.06, q.y);
	float w_base = smoothstep(0.22, 0.07, q.y);
	float qx2 = q.x * q.x;
	float vx = q.x * (0.62 * w_crown + 0.45 * w_base);
	float vy = mix(0.46, 0.26 - clamp(qx2 * 0.62, 0.0, 0.56), w_crown) + clamp(qx2 * 0.30, 0.0, 0.16) * w_base;

	float ph0 = fract(flow_t);
	float ph1 = fract(flow_t + 0.5);
	float w0 = 1.0 - abs(ph0 * 2.0 - 1.0);
	float w1 = 1.0 - w0;

	vec2 base_bp = vec2(q.x, q.y * 2.0) * 1.15 + domain_offset;
	vec2 flow_v = vec2(vx, vy * 2.0) * 0.68;
	vec2 p0 = base_bp - flow_v * (ph0 - 0.5);
	vec2 p1 = base_bp - flow_v * (ph1 - 0.5) + vec2(5.3, -3.7);
	return cloud_billow(p0) * w0 + cloud_billow(p1) * w1;
}

// Individual rolling cumulus puff with smooth birth, toroidal arch, and non-stopping logarithmic drift.
float cloud_roll_puff(vec2 q, vec2 start_c, vec2 end_c, float r_max, float age, float t0, float rate, float shrink) {
	float pa = max(age - t0, 0.0);
	if (pa <= 0.001) {
		return 2.0;
	}
	float tr = (1.0 - exp(-pa * rate)) * 0.72 + log(1.0 + pa * 1.15) * 0.22;
	float grow = (1.0 - exp(-pa * 8.0)) * (1.0 + log(1.0 + pa * 0.65) * 0.14);
	vec2 pos = mix(start_c, end_c, tr);
	pos.y += sin(clamp(tr, 0.0, 1.0) * PI) * 0.032;
	return cloud_puff_ball(q, pos, r_max * grow * shrink);
}

// Rising flanking stem puff with smooth base birth and crown-underside absorption (zero pop reset).
float cloud_stem_puff(vec2 q, float side, float phase_off, float age, float head_y, float x_base, float r_base, float shrink, float stem_env) {
	float u = fract(age * 0.44 + phase_off);
	float py = mix(0.11, max(0.16, head_y - 0.10), u);
	float px = side * (x_base + sin(u * PI) * 0.045);
	float r_env = smoothstep(0.0, 0.24, u) * smoothstep(1.0, 0.72, u);
	float r = r_base * r_env * shrink * stem_env;
	if (r <= 0.004) {
		return 2.0;
	}
	return cloud_puff_ball(q, vec2(px, py), r);
}

// Dynamic rolling puff skeleton: toroidal crown + rising hourglass stem + compact asymmetric base surge.
float cloud_skeleton_sdf(
	vec2 q,
	float age,
	float head_y,
	float rise_progress,
	float cascade_progress,
	float surge_progress,
	float dissolve_progress,
	vec2 domain_offset
) {
	float shrink = mix(1.0, 0.62, dissolve_progress);
	float asym = sin(domain_offset.x * 1.37) * 0.022;
	float crown_soft = mix(0.92, 1.0, smoothstep(0.0, 0.18, cascade_progress + age * 0.45));

	// A) Individual-puff toroidal crown (originates at ignition fireball and cascades outward & downward).
	float d_cap = cloud_roll_puff(q, vec2(asym * 0.4, head_y - 0.07), vec2(asym * 0.8, head_y - 0.05), 0.25 * crown_soft, age, 0.00, 3.6, shrink);
	d_cap = pvfx_smin(d_cap, cloud_roll_puff(q, vec2(0.0, head_y - 0.09), vec2(-asym * 0.5, head_y - 0.14), 0.29 * crown_soft, age, 0.01, 3.1, shrink), 0.095);
	d_cap = pvfx_smin(d_cap, cloud_roll_puff(q, vec2(-0.04, head_y - 0.05), vec2(-0.18 + asym, head_y - 0.03), 0.22, age, 0.03, 3.1, shrink), 0.09);
	d_cap = pvfx_smin(d_cap, cloud_roll_puff(q, vec2(0.05, head_y - 0.04), vec2(0.19 + asym, head_y - 0.04), 0.21, age, 0.03, 3.0, shrink), 0.09);

	// Upper shoulder billows.
	d_cap = pvfx_smin(d_cap, cloud_roll_puff(q, vec2(-0.08, head_y - 0.02), vec2(-0.37 + asym, head_y - 0.03), 0.23, age, 0.05, 2.7, shrink), 0.09);
	d_cap = pvfx_smin(d_cap, cloud_roll_puff(q, vec2(0.09, head_y - 0.01), vec2(0.36 + asym * 0.8, head_y - 0.02), 0.24, age, 0.06, 2.6, shrink), 0.09);
	d_cap = pvfx_smin(d_cap, cloud_roll_puff(q, vec2(-0.14, head_y - 0.02), vec2(-0.56 + asym, head_y - 0.08), 0.22, age, 0.08, 2.4, shrink), 0.09);
	d_cap = pvfx_smin(d_cap, cloud_roll_puff(q, vec2(0.15, head_y - 0.02), vec2(0.55 + asym, head_y - 0.07), 0.21, age, 0.09, 2.35, shrink), 0.09);

	// Mid overhanging wings (roll outward AND curl downward).
	d_cap = pvfx_smin(d_cap, cloud_roll_puff(q, vec2(-0.24, head_y - 0.04), vec2(-0.77 + asym, head_y - 0.14), 0.20, age, 0.11, 2.15, shrink), 0.085);
	d_cap = pvfx_smin(d_cap, cloud_roll_puff(q, vec2(0.25, head_y - 0.03), vec2(0.75 + asym, head_y - 0.15), 0.19, age, 0.12, 2.10, shrink), 0.085);
	d_cap = pvfx_smin(d_cap, cloud_roll_puff(q, vec2(-0.36, head_y - 0.06), vec2(-0.94 + asym, head_y - 0.20), 0.17, age, 0.16, 1.95, shrink), 0.08);
	d_cap = pvfx_smin(d_cap, cloud_roll_puff(q, vec2(0.35, head_y - 0.05), vec2(0.91 + asym, head_y - 0.21), 0.16, age, 0.18, 1.90, shrink), 0.08);

	// Underside curling scroll pillows embracing the fire cavity and sealing the stem junction.
	d_cap = pvfx_smin(d_cap, cloud_roll_puff(q, vec2(-0.46, head_y - 0.14), vec2(-0.40 + asym * 0.5, head_y - 0.24), 0.19, age, 0.19, 2.2, shrink), 0.095);
	d_cap = pvfx_smin(d_cap, cloud_roll_puff(q, vec2(0.47, head_y - 0.13), vec2(0.38 + asym * 0.5, head_y - 0.23), 0.18, age, 0.20, 2.15, shrink), 0.095);
	d_cap = pvfx_smin(d_cap, cloud_roll_puff(q, vec2(-0.28, head_y - 0.15), vec2(-0.20, head_y - 0.23), 0.19, age, 0.22, 2.35, shrink), 0.10);
	d_cap = pvfx_smin(d_cap, cloud_roll_puff(q, vec2(0.27, head_y - 0.14), vec2(0.20, head_y - 0.22), 0.19, age, 0.24, 2.30, shrink), 0.10);

	// B) Living ascending hourglass stem + 2 staggered cycles of rising flanking puffs.
	float col_h = max(0.14, head_y - 0.08);
	float t_y = clamp((q.y - 0.07) / max(col_h - 0.07, 0.05), 0.0, 1.0);
	float waist = 1.0 - 0.16 * sin(t_y * PI);
	float col_w = mix(0.15, 0.23, clamp(rise_progress, 0.0, 1.0)) * waist * mix(1.0, 0.56, dissolve_progress);
	float yc = clamp(q.y, 0.07, col_h);
	float d_trunk = length(vec2(q.x, (q.y - yc) * 2.0)) - col_w;

	float stem_env = smoothstep(0.28, 0.48, head_y);
	if (stem_env > 0.01) {
		d_trunk = pvfx_smin(d_trunk, cloud_stem_puff(q, -1.0, 0.00, age, head_y, 0.18, 0.18, shrink, stem_env), 0.09);
		d_trunk = pvfx_smin(d_trunk, cloud_stem_puff(q,  1.0, 0.14, age, head_y, 0.19, 0.17, shrink, stem_env), 0.09);
		d_trunk = pvfx_smin(d_trunk, cloud_stem_puff(q, -1.0, 0.36, age, head_y, 0.21, 0.19, shrink, stem_env), 0.09);
		d_trunk = pvfx_smin(d_trunk, cloud_stem_puff(q,  1.0, 0.52, age, head_y, 0.20, 0.18, shrink, stem_env), 0.09);
		d_trunk = pvfx_smin(d_trunk, cloud_stem_puff(q, -1.0, 0.70, age, head_y, 0.17, 0.16, shrink, stem_env), 0.085);
		d_trunk = pvfx_smin(d_trunk, cloud_stem_puff(q,  1.0, 0.84, age, head_y, 0.18, 0.17, shrink, stem_env), 0.085);
	}

	// C) Compact, asymmetric, rolling 2.5D base surge (~55-60% of crown width, max |q.x| <= 0.62).
	float s_fade = mix(1.0, 0.70, smoothstep(0.55, 1.85, max(age - 0.06, 0.0)))
		* mix(1.0, 0.56, dissolve_progress)
		* mix(0.88, 1.0, smoothstep(0.0, 0.25, surge_progress + age * 0.5));
	float d_surge = cloud_roll_puff(q, vec2(-0.04, 0.078), vec2(-0.11 + asym * 0.3, 0.088), 0.110, age, 0.04, 2.95, s_fade);
	d_surge = pvfx_smin(d_surge, cloud_roll_puff(q, vec2(0.06, 0.075), vec2(0.15 + asym * 0.3, 0.090), 0.106, age, 0.05, 2.85, s_fade), 0.075);
	d_surge = pvfx_smin(d_surge, cloud_roll_puff(q, vec2(-0.14, 0.088), vec2(-0.31 + asym * 0.5, 0.118), 0.128, age, 0.08, 2.75, s_fade), 0.08);
	d_surge = pvfx_smin(d_surge, cloud_roll_puff(q, vec2(0.16, 0.092), vec2(0.34 + asym * 0.5, 0.124), 0.122, age, 0.10, 2.65, s_fade), 0.08);
	d_surge = pvfx_smin(d_surge, cloud_roll_puff(q, vec2(-0.22, 0.098), vec2(-0.46 + asym * 0.5, 0.142), 0.106, age, 0.13, 2.55, s_fade), 0.075);
	d_surge = pvfx_smin(d_surge, cloud_roll_puff(q, vec2(0.22, 0.095), vec2(0.44 + asym * 0.5, 0.134), 0.100, age, 0.15, 2.50, s_fade), 0.075);
	float wisp_fade = s_fade * mix(1.0, 0.72, smoothstep(0.65, 1.75, max(age - 0.18, 0.0)));
	d_surge = pvfx_smin(d_surge, cloud_roll_puff(q, vec2(-0.29, 0.106), vec2(-0.54 + asym * 0.4, 0.160), 0.068, age, 0.19, 2.45, wisp_fade), 0.065);
	d_surge = pvfx_smin(d_surge, cloud_roll_puff(q, vec2(0.27, 0.104), vec2(0.51 + asym * 0.4, 0.152), 0.064, age, 0.21, 2.40, wisp_fade), 0.065);

	float d = pvfx_smin(d_cap, d_trunk, 0.105);
	return pvfx_smin(d, d_surge, 0.085);
}

// Evaluates rolling cumulus SDF, 2-tap toroidal billow, 3D pseudo-normal, warm bounce & cooling fire chamber.
bool cloud_eval_field(
	vec2 snapped_uv,
	vec2 res,
	float step_t,
	float rise_progress,
	float cascade_progress,
	float surge_progress,
	float dissolve_progress,
	float beam_collapse,
	float scroll_speed,
	float noise_turbulence,
	float heat_shift,
	vec2 domain_offset,
	out float fire_density,
	out float smoke_shade,
	out float warm_bounce
) {
	fire_density = 0.0;
	smoke_shade = 0.0;
	warm_bounce = 0.0;

	if (dissolve_progress >= 0.999) {
		return false;
	}
	if (abs(snapped_uv.x - 0.5) > 0.485 || snapped_uv.y < 0.015) {
		return false;
	}

	float aspect = res.x / max(res.y, 1.0);
	float y_up = 1.0 - snapped_uv.y;
	vec2 q = vec2((snapped_uv.x - 0.5) * 2.0 * aspect, y_up);

	// Soft 2.5D curved ground clearance lets rounded bottom puffs keep scalloped arcs.
	float g_floor = 0.018 + q.x * q.x * 0.014;
	if (q.y < g_floor) {
		return false;
	}

	float age = clamp(step_t, 0.0, 4.5) + rise_progress * 0.05;
	float head_y = cloud_head_y(age);
	float flow_t = age * max(scroll_speed, 0.2) * 0.26;

	float d_skel = cloud_skeleton_sdf(q, age, head_y, rise_progress, cascade_progress, surge_progress, dissolve_progress, domain_offset);
	if (d_skel > 0.22) {
		return false;
	}

	// 2-tap toroidal vortex billow heightfield (continuously rolls up stem and curls down wings).
	float h_billow = cloud_billow_flow(q, head_y, flow_t, domain_offset);
	float amp = mix(0.11, 0.19, clamp(noise_turbulence, 0.0, 1.2));
	float carve = max(h_billow - 0.36, -0.14);
	float d_cloud = d_skel - carve * amp;
	if (d_cloud > 0.0) {
		return false;
	}

	float height_bias = (1.0 - y_up) * 0.26;
	if (dissolve_progress > 0.02 && (h_billow * 0.72 + height_bias) < dissolve_progress * 1.12) {
		return false;
	}

	// Finite-difference 3D spherical pseudo-normal across composite cloud height.
	float eps_x = 0.040;
	float eps_y = 0.020; // equals 0.040 in isotropic pixel units
	float dx_skel = cloud_skeleton_sdf(q + vec2(eps_x, 0.0), age, head_y, rise_progress, cascade_progress, surge_progress, dissolve_progress, domain_offset);
	float dy_skel = cloud_skeleton_sdf(q + vec2(0.0, eps_y), age, head_y, rise_progress, cascade_progress, surge_progress, dissolve_progress, domain_offset);
	float hx_billow = cloud_billow_flow(q + vec2(eps_x, 0.0), head_y, flow_t, domain_offset);
	float hy_billow = cloud_billow_flow(q + vec2(0.0, eps_y), head_y, flow_t, domain_offset);

	float h_c = clamp(-d_cloud * 2.6, 0.0, 1.0) * 0.56 + h_billow * 0.44;
	float d_cx = dx_skel - max(hx_billow - 0.36, -0.14) * amp;
	float d_cy = dy_skel - max(hy_billow - 0.36, -0.14) * amp;
	float h_x = clamp(-d_cx * 2.6, 0.0, 1.0) * 0.56 + hx_billow * 0.44;
	float h_y = clamp(-d_cy * 2.6, 0.0, 1.0) * 0.56 + hy_billow * 0.44;

	vec3 puff_n = normalize(vec3((h_c - h_x) * 3.8, (h_c - h_y) * 3.8, 0.42));
	vec3 l_key = normalize(vec3(-0.55, 0.72, 0.44));
	smoke_shade = clamp(dot(puff_n, l_key) * 0.56 + 0.46 + (y_up - 0.42) * 0.16, 0.10, 1.0);

	// Physical fireball-to-smoke cooling: blazing whole cloud stays fiery through detonation,
	// then cools naturally from outside inward across the final frames before dissolving.
	float body_depth = clamp(-d_cloud * 3.4, 0.0, 1.0);
	float birth_heat = exp(-age * 4.4) * smoothstep(0.0, 0.08, -d_cloud);
	float edge_cool_bias = clamp(length(vec2(q.x * 0.72, (q.y - (head_y - 0.16)) * 1.15)) * 0.55 + (1.0 - body_depth) * 0.48, 0.0, 1.15);
	float late_cool = smoothstep(1.15, 1.85, age) * 0.30;
	float dis_cool = smoothstep(0.0, 0.56, dissolve_progress) * 0.95;
	float cool_p = clamp(late_cool + dis_cool, 0.0, 1.25);

	float puff_lit = smoke_shade * 0.30 + h_billow * 0.24 + body_depth * 0.22;
	float body_fire_hot = 0.19 + puff_lit;
	float body_cool_drop = cool_p * (0.48 + edge_cool_bias * 0.62);
	float body_fire = clamp(body_fire_hot - body_cool_drop, 0.0, 0.78);

	// Dynamic head_y-tracked roaring fire chamber with turbulent billowing sway (no straight laser rod).
	float col_top = max(0.14, head_y - 0.12);
	float col_yc = clamp(q.y, 0.08, col_top);
	float col_sway = sin(q.y * 11.0 - age * 5.2 + domain_offset.y * 0.2) * 0.032;
	float col_w_scale = mix(0.24, 0.18, smoothstep(0.25, 1.35, age));
	float col_dist = length(vec2((q.x - col_sway) / col_w_scale, (q.y - col_yc) * 5.0));
	float col_cool = mix(1.0, 0.86, smoothstep(0.65, 1.55, age));
	float col_fire = clamp(1.0 - col_dist + (h_billow - 0.44) * 0.82, 0.0, 1.0) * col_cool;

	float cav_rx = mix(0.24, 0.58, 1.0 - exp(-age * 2.8));
	float cav_cy = head_y - 0.19;
	float cav_fire = clamp(
		1.0 - length(vec2((q.x - col_sway * 0.5) / cav_rx, (q.y - cav_cy) * 2.7)) + (h_billow - 0.42) * 0.72,
		0.0, 1.0
	);

	float base_cool = mix(1.0, 0.78, smoothstep(0.60, 1.45, age));
	float base_fire = clamp(
		1.0 - length(vec2(q.x / 0.25, (q.y - 0.10) * 5.4)) + (h_billow - 0.45) * 0.48,
		0.0, 1.0
	) * base_cool;

	float core_fire = max(max(col_fire * (0.88 + (1.0 - beam_collapse) * 0.22), cav_fire * 1.04), base_fire) - cool_p * 0.62;
	fire_density = clamp(
		max(core_fire, body_fire) + birth_heat * 0.75 + heat_shift - dissolve_progress * 0.42,
		0.0, 1.0
	);

	// Smooth C-infinity warm bounce light on smoke puffs facing the internal fire spine.
	vec2 fire_target = vec2(0.0, clamp(q.y, 0.12, max(0.18, head_y - 0.14)));
	vec2 to_f = vec2(fire_target.x - q.x, (fire_target.y - q.y) * 2.0);
	float fd = length(to_f);
	vec2 dir_f = to_f / max(fd, 0.10);
	float face_fire = clamp(dot(puff_n.xy, dir_f) * 0.74 + 0.34, 0.0, 1.0);
	float prox = clamp(1.0 - fd * 0.92, 0.0, 1.0);
	warm_bounce = clamp(
		(face_fire * prox * 1.32 + smoothstep(0.06, 0.42, fire_density) * 0.55) * (1.0 - dissolve_progress * 0.85),
		0.0, 1.0
	);
	return true;
}
