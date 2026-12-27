shader_type canvas_item;

#include "res://common/pixel_vfx.gdshaderinc"
#include "flying_sword_shape.gdshaderinc"

uniform sampler2D color_ramp : filter_nearest, repeat_disable;
uniform int ramp_steps = 6;
uniform float anim_time = 0.0;
uniform float dissolve : hint_range(0.0, 1.0) = 0.0;
uniform float charge_flash : hint_range(0.0, 1.0) = 0.0;
uniform float seed_offset = 0.0;
uniform float noise_turbulence : hint_range(0.0, 2.0) = 0.30;
uniform float hdr_scale : hint_range(0.1, 8.0) = 1.0;

void fragment() {
	vec2 p = fs_pixel_coord(UV);
	int region = fs_sword_region(p);
	if (region == 0) {
		discard;
	}
	if (fs_dissolve_discard(p, dissolve, seed_offset, noise_turbulence, FRAGCOORD.xy)) {
		discard;
	}

	float t = 0.0;
	if (region == 1) {
		t = 0.0;
	} else if (region == 2) {
		t = 0.34;
	} else if (region == 4) {
		t = 0.50;
	} else if (region == 3) {
		t = 0.72;
	} else {
		t = 0.94;
	}

	// Subtle stepped sheen glint sweeping forward along upper bevel during idle hover
	float st = pvfx_step_time(anim_time, 18.0);
	float sheen_x = mix(-6.0, 12.0, fract(st * 0.65 + seed_offset * 0.29));
	if (region == 3 && abs(p.x - sheen_x) < 1.2) {
		t = 0.94;
	}

	float flash_weight = (region == 1) ? 0.42 : 0.92;
	t = mix(t, 1.0, charge_flash * flash_weight);

	vec3 col = pvfx_sample_ramp(color_ramp, t, ramp_steps) * hdr_scale;
	COLOR = vec4(col, 1.0);
}
