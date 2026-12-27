shader_type canvas_item;
render_mode unshaded;

// Mix Color layer shader for spatial fissure portals and expanding ground-impact ellipses.
// Uses Cartesian unit_dir periodic noise (zero atan() seams) and explicit anim_time.
// No hdr_scale uniform on Mix layer so obsidian rims and gold crests stay crisp.

#include "res://common/pixel_vfx.gdshaderinc"

uniform sampler2D color_ramp : filter_nearest, repeat_disable;
uniform int ramp_steps = 6;
uniform float anim_time = 0.0;
uniform vec2 canvas_size = vec2(64.0, 48.0);
uniform vec2 ellipse_radii = vec2(26.0, 13.0);
uniform float tilt_rad = 0.0;
uniform float open_progress = 0.0;
uniform float pulse_boost = 0.0;
uniform float seed_offset = 0.0;
uniform float is_impact_ring = 0.0;
uniform float noise_turbulence = 0.35;

vec3 sr_ramp(int idx) {
	int safe_steps = max(ramp_steps, 1);
	int cidx = clamp(idx, 0, safe_steps - 1);
	return pvfx_sample_ramp(color_ramp, (float(cidx) + 0.5) / float(safe_steps), safe_steps);
}

void fragment() {
	float open_c = clamp(open_progress, 0.0, 1.0);
	if (open_c <= 0.01) {
		discard;
	}

	vec2 px = pvfx_pixel_pos(UV, canvas_size, canvas_size * 0.5);
	float ct = cos(tilt_rad);
	float st = sin(tilt_rad);
	vec2 px_rot = vec2(ct * px.x + st * px.y, -st * px.x + ct * px.y);

	vec2 safe_radii = max(ellipse_radii * max(open_c, 0.001), vec2(0.001));
	vec2 p_norm = px_rot / safe_radii;
	float r = length(p_norm);
	vec2 unit_dir = p_norm / max(r, 0.0001);

	float t_step = pvfx_step_time(anim_time, 15.0);
	float n = pvfx_fbm3(unit_dir * 2.4 + vec2(r * 1.8 - t_step * 1.6, seed_offset));
	float n2 = pvfx_fbm3(unit_dir * 3.8 + vec2(-r * 2.2 - t_step * 1.1, seed_offset + 7.3));

	// Approximate signed distance in logical pixels perpendicular to the ellipse boundary
	float grad_len = max(length(unit_dir / safe_radii), 0.0001);

	if (is_impact_ring >= 0.5) {
		// Expanding thin concentric ground-impact ellipse ring with 1px dark outline
		float jag = (n - 0.5) * noise_turbulence * 0.14;
		float r_j = r + jag;
		float rim_px = (r_j - 1.0) / grad_len;

		bool in_outer_ring = (rim_px >= -2.5 && rim_px <= 1.2);
		bool in_echo_ring = (open_c < 0.78) && (abs(r_j - 0.68) <= grad_len * 0.9);

		if (!in_outer_ring && !in_echo_ring) {
			discard;
		}

		float life_alpha = clamp((1.0 - open_c) * 2.1, 0.0, 1.0) * smoothstep(0.0, 0.10, open_c);
		if (in_echo_ring && !in_outer_ring) {
			life_alpha *= 0.55;
		}
		if (pvfx_dither_discard(life_alpha, FRAGCOORD.xy)) {
			discard;
		}

		int idx = 0;
		if (in_outer_ring) {
			if (rim_px > 0.2 || rim_px < -1.6) {
				idx = 0;
			} else {
				idx = (open_c < 0.45 || pulse_boost > 0.25) ? 3 : 2;
			}
		} else {
			idx = (n2 > 0.55) ? 2 : 0;
		}

		COLOR = vec4(sr_ramp(idx), 1.0);
	} else {
		// Spatial fissure portal: dark void core, jagged 1px obsidian rim, concentric wave rings
		float jag = (n - 0.5) * noise_turbulence * 0.26 + (n2 - 0.5) * noise_turbulence * 0.12;
		float r_j = r + jag;
		float rim_px = (r_j - 1.0) / grad_len;

		if (rim_px > 1.1) {
			discard;
		}

		float fade = smoothstep(0.0, 0.28, open_c);
		if (pvfx_dither_discard(fade, FRAGCOORD.xy)) {
			discard;
		}

		int idx = 0;
		float p_boost = clamp(pulse_boost, 0.0, 1.0);

		if (rim_px >= -0.35) {
			// Crisp jagged 1px darkest outer rim
			idx = 0;
		} else if (rim_px >= -1.85) {
			// Inner portal rim lip
			idx = (p_boost > 0.35) ? 3 : 2;
		} else if (r_j < 0.40) {
			// Deep spatial void center
			idx = (n2 > 0.72 && p_boost > 0.2) ? 1 : 0;
		} else {
			// Subtle concentric dark-mid wave rings inside the fissure
			float wave = sin((r * 8.5 - t_step * 4.2 + n * 1.4) * 3.14159);
			if (wave > 0.58) {
				idx = (p_boost > 0.45) ? 3 : 2;
			} else if (wave > 0.08) {
				idx = 1;
			} else {
				idx = 0;
			}
		}

		COLOR = vec4(sr_ramp(idx), 1.0);
	}
}
