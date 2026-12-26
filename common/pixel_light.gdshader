shader_type canvas_item;
render_mode blend_add;

// Standard Light layer material for GPU pixel VFX (additive glow sprites & Light Twin particles).
// Placed above Color/Soft layers inside PixelVFXLayer. Keep light_strength modest to avoid washing out cores.
uniform float light_strength : hint_range(0.0, 4.0) = 1.0;
uniform float quantize_steps : hint_range(0.0, 32.0, 1.0) = 0.0;
uniform float hdr_scale : hint_range(0.1, 8.0) = 1.0;

void fragment() {
	vec3 c = COLOR.rgb * COLOR.a * light_strength;
	if (quantize_steps > 0.0) {
		c = floor(c * quantize_steps + 0.5) / quantize_steps;
	}
	COLOR = vec4(c * hdr_scale, 1.0);
}
