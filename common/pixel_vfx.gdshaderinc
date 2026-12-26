// Shared GPU pixel VFX shader library for Godot 4.8 Forward+
// Usage: #include "res://common/pixel_vfx.gdshaderinc"
// Note: Pass explicit anim_time uniform from GDScript instead of reading built-in clock,
// so hit-stop freezes and deterministic frame captures stay exact.

const float PVFX_BAYER4[16] = float[](
	0.0, 8.0, 2.0, 10.0,
	12.0, 4.0, 14.0, 6.0,
	3.0, 11.0, 1.0, 9.0,
	15.0, 7.0, 13.0, 5.0
);

// GPU-safe integer modulo (handles negative dividends consistently across drivers)
int pvfx_imod(int a, int b) {
	return a - b * int(floor(float(a) / float(b)));
}

// Snap normalized UV to pixel center of a logical resolution grid
vec2 pvfx_snap_uv(vec2 uv, vec2 res) {
	vec2 safe_res = max(res, vec2(1.0));
	return (floor(uv * safe_res) + 0.5) / safe_res;
}

// Convert UV to integer-centered pixel coordinates relative to origin_px
vec2 pvfx_pixel_pos(vec2 uv, vec2 canvas_size, vec2 origin_px) {
	vec2 safe_size = max(canvas_size, vec2(1.0));
	return floor(uv * safe_size) + 0.5 - origin_px;
}

// Quantize explicit anim_time to discrete pixel-animation FPS (fps <= 0 disables stepping)
float pvfx_step_time(float anim_time, float fps) {
	if (fps <= 0.0) {
		return anim_time;
	}
	return floor(anim_time * fps) / fps;
}

float pvfx_hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

float pvfx_hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float pvfx_value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = pvfx_hash21(i);
	float b = pvfx_hash21(i + vec2(1.0, 0.0));
	float c = pvfx_hash21(i + vec2(0.0, 1.0));
	float d = pvfx_hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float pvfx_fbm3(vec2 p) {
	float v = pvfx_value_noise(p) * 0.56;
	v += pvfx_value_noise(p * 2.03 + vec2(4.1, 1.9)) * 0.29;
	v += pvfx_value_noise(p * 4.11 - vec2(1.7, 3.3)) * 0.15;
	return v;
}

float pvfx_smin(float a, float b, float k) {
	float h = clamp(0.5 + 0.5 * (b - a) / max(k, 0.001), 0.0, 1.0);
	return mix(b, a, h) - k * h * (1.0 - h);
}

// 4x4 ordered Bayer threshold in [0.03125 .. 0.96875]
float pvfx_bayer4(vec2 frag_xy) {
	int x = pvfx_imod(int(floor(frag_xy.x)), 4);
	int y = pvfx_imod(int(floor(frag_xy.y)), 4);
	return (PVFX_BAYER4[y * 4 + x] + 0.5) / 16.0;
}

// Color layer: returns true when pixel should be discarded (1-bit hard ordered dither)
bool pvfx_dither_discard(float alpha, vec2 frag_xy) {
	return alpha < pvfx_bayer4(frag_xy);
}

// Soft layer: 32-step Bayer-dithered translucency (prevents checkerboard smoke & banding)
float pvfx_soft_alpha(float alpha, vec2 frag_xy) {
	float a = clamp(alpha, 0.0, 1.0);
	return floor(a * 32.0 + pvfx_bayer4(frag_xy)) / 32.0;
}

// Discrete hard-stepped 1D ramp lookup (t in 0..1)
vec3 pvfx_sample_ramp(sampler2D ramp_tex, float t, int steps) {
	int safe_steps = max(steps, 1);
	float clamped_t = clamp(t, 0.0, 1.0);
	float idx = min(floor(clamped_t * float(safe_steps)), float(safe_steps - 1));
	float u = (idx + 0.5) / float(safe_steps);
	return texture(ramp_tex, vec2(u, 0.5)).rgb;
}

// Snap an arbitrary RGB color to the closest entry in a 1D palette texture (no-op if pal_size <= 0)
vec3 pvfx_snap_palette(vec3 col, sampler2D pal_tex, int pal_size) {
	if (pal_size <= 0) {
		return col;
	}
	float best = 1e9;
	vec3 pick = col;
	for (int i = 0; i < pal_size; i++) {
		vec3 q = texelFetch(pal_tex, ivec2(i, 0), 0).rgb;
		vec3 d = q - col;
		float e = dot(d, d);
		if (e < best) {
			best = e;
			pick = q;
		}
	}
	return pick;
}

// Combined Color/Soft layer filter. Returns true when fragment should be discarded.
bool pvfx_apply_pixel(inout vec4 c, vec2 frag_xy, float alpha_scale, bool translucent, sampler2D pal_tex, int pal_size) {
	float a = c.a * alpha_scale;
	if (translucent) {
		float sa = pvfx_soft_alpha(a, frag_xy);
		if (sa <= 0.0) {
			return true;
		}
		c = vec4(pvfx_snap_palette(c.rgb, pal_tex, pal_size), sa);
		return false;
	}
	if (pvfx_dither_discard(a, frag_xy)) {
		return true;
	}
	c = vec4(pvfx_snap_palette(c.rgb, pal_tex, pal_size), 1.0);
	return false;
}
