// Shared discrete pixel sword geometry & dissolve mask for flying_swords Mix/Add layers.
// Requires: #include "res://common/pixel_vfx.gdshaderinc" before this file.

vec2 fs_pixel_coord(vec2 uv) {
	return floor(uv * vec2(32.0, 12.0)) + 0.5 - vec2(16.0, 6.0);
}

bool fs_is_body(vec2 p) {
	float x = p.x;
	float ay = abs(p.y);

	// Pommel: x in [-14.5, -12.0] (1px left safety margin at x = -15.5)
	if (x >= -15.0 && x < -14.0) {
		return ay <= 0.6;
	}
	if (x >= -14.0 && x < -12.0) {
		return ay <= 1.6;
	}

	// Grip: x in [-12.0, -8.0] (2px tall unbroken bar connecting pommel to crossguard)
	if (x >= -12.0 && x < -8.0) {
		return ay <= 0.6;
	}

	// Winged flared crossguard: x in [-8.0, -5.0], |y| <= 4.5 (1px top/bottom margin at |y| = 5.5)
	if (x >= -8.0 && x < -7.0) {
		return ay <= 3.6;
	}
	if (x >= -7.0 && x < -6.0) {
		return ay <= 4.5;
	}
	if (x >= -6.0 && x < -5.0) {
		return ay <= 3.6;
	}

	// Blade: x in [-5.0, 14.5], tapering to sharp needle tip at (14.5, 0.0)
	if (x >= -5.0 && x <= 7.0) {
		return ay <= 2.6;
	}
	if (x > 7.0 && x <= 11.6) {
		return ay <= 1.6;
	}
	if (x > 11.6 && x <= 14.6) {
		return ay <= 0.6;
	}

	return false;
}

// Returns discrete region ID:
// 0 = outside
// 1 = 1px dark outline (outer rim of wide blade & crossguard wings only)
// 2 = lower shaded bevel (y > 0) & grip bar
// 3 = upper bright bevel (y < 0) & sharp tip lower edge
// 4 = crossguard / pommel accent (never broken into floating dots)
// 5 = 1px central upper spine bright ridge (p.y in (-1.0, 0.0))
int fs_sword_region(vec2 p) {
	if (!fs_is_body(p)) {
		return 0;
	}

	// Pommel stays solid non-outline accent so it never floats detached
	if (p.x < -12.0) {
		return 4;
	}

	// Grip stays solid shaded bevel connecting pommel cleanly to crossguard
	if (p.x < -8.0) {
		return 2;
	}

	// Winged crossguard: dark 1px outline only at outermost wing crest tips
	if (p.x < -5.0) {
		bool wing_edge = (abs(p.y) >= 3.0) && !fs_is_body(p + vec2(0.0, sign(p.y)));
		return wing_edge ? 1 : 4;
	}

	// Sharp needle tip stays gleaming non-outline steel/ridge
	if (p.x > 11.6) {
		return (p.y < 0.0) ? 5 : 3;
	}

	// Wide & tapered blade: 1px dark outline on top/bottom edges only
	if (!fs_is_body(p + vec2(0.0, 1.0)) || !fs_is_body(p + vec2(0.0, -1.0))) {
		return 1;
	}

	// Crisp 1px upper spine spirit ridge running cleanly along the blade
	if (p.y < 0.0 && p.y > -1.0 && p.x >= -5.0 && p.x <= 11.6) {
		return 5;
	}

	// Upper bright bevel vs lower shaded bevel
	if (p.y < 0.0) {
		return 3;
	}
	return 2;
}

// Shared directional + noisy Bayer 4x4 dissolve check so Mix and Add layers discard identically
bool fs_dissolve_discard(vec2 p, float dissolve, float seed_offset, float noise_turbulence, vec2 frag_xy) {
	if (dissolve <= 0.0) {
		return false;
	}
	if (dissolve >= 1.0) {
		return true;
	}
	float dir_bias = clamp((p.x + 15.0) / 30.0, 0.0, 1.0) * 0.28;
	float n = pvfx_value_noise(floor(p) * 0.55 + vec2(seed_offset * 3.7, seed_offset * 1.9));
	float turb = clamp(noise_turbulence + 0.5, 0.0, 2.0);
	float alpha = clamp((1.0 - dissolve) * 1.38 - dir_bias + (n - 0.5) * 0.35 * turb, 0.0, 1.0);
	return pvfx_dither_discard(alpha, frag_xy);
}
