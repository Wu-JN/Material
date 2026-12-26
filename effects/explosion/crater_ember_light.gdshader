shader_type canvas_item;
render_mode blend_add;

// LightLayer (Add): outside-in cooling ember glow inside crater cracks & obsidian crust veins.
// Shares exact deterministic geometry with CraterDecal via crater_math.gdshaderinc.
#include "res://common/pixel_vfx.gdshaderinc"
#include "crater_math.gdshaderinc"

uniform sampler2D color_ramp : filter_nearest, repeat_disable;
uniform float pixel_res : hint_range(32.0, 256.0) = 208.0;
uniform float ember_heat : hint_range(0.0, 1.0) = 1.0;
uniform float decal_alpha : hint_range(0.0, 1.0) = 1.0;
uniform float seed_offset = 0.0;
uniform float glow_intensity : hint_range(0.0, 6.0) = 2.0;
uniform float light_strength : hint_range(0.0, 4.0) = 0.62;

void fragment() {
	if (decal_alpha <= 0.01 || ember_heat <= 0.01 || light_strength <= 0.001) {
		discard;
	}
	float res = max(pixel_res, 16.0);
	vec2 px = floor(UV * res);
	if (pvfx_dither_discard(decal_alpha, FRAGCOORD.xy)) {
		discard;
	}
	vec2 p = ((px + 0.5) / res) * 2.0 - 1.0;

	int layer_id = 0;
	float glow_energy = 0.0;
	float crack_dist = 1.0;
	if (!crater_eval_detail(p, px, seed_offset, layer_id, glow_energy, crack_dist)) {
		discard;
	}
	if (glow_energy <= 0.05) {
		discard;
	}

	// Outside-in cooling: outer hairline spiderweb cracks darken first, molten veins linger longest.
	float local_heat = clamp(ember_heat * 1.45 - crack_dist * 0.58, 0.0, 1.0);
	float glow_mask = glow_energy * local_heat;
	if (glow_mask <= 0.22) {
		discard;
	}

	vec3 col = glow_mask > 0.58
		? pvfx_sample_ramp(color_ramp, 0.96, 5)
		: pvfx_sample_ramp(color_ramp, 0.64, 5);
	COLOR = vec4(col * glow_intensity * light_strength, 1.0);
}
