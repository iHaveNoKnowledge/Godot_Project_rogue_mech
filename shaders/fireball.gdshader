shader_type spatial;
// Fireball sprite that cools into dark smoke. The flipbook is baked from a 3D fluid simulation:
//   R = temperature, G = light from the sides, B = light from the top, A = opacity.
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled, shadows_disabled;

#include "res://shaders/flipbook_puff.gdshaderinc"

uniform float energy = 5.0;

void fragment() {
	vec4 s = sample_puff(UV);
	float h = s.r;
	// Black-body style ramp: deep red, orange, yellow, then near white.
	vec3 glow = vec3(h * 1.6, h * h * 1.1, h * h * h * h * 0.7) * h;
	ALBEDO = vec3(0.028, 0.026, 0.026) * (0.4 + s.b);
	AO = s.b;
	ROUGHNESS = 1.0;
	EMISSION = glow * energy * COLOR.rgb;
	ALPHA = s.a * COLOR.a * soft_fade(VERTEX, SCREEN_UV, INV_PROJECTION_MATRIX);
}
