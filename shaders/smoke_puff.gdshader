shader_type spatial;
// Lit smoke sprite. The flipbook is baked from a 3D fluid simulation:
//   R / G / B = light reaching the puff from its right / left / top, A = opacity.
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled, shadows_disabled;

#include "res://shaders/flipbook_puff.gdshaderinc"

uniform float ambient_scatter : hint_range(0.0, 1.0) = 0.35; // light leaking through the puff

varying vec3 v_lobes;

void fragment() {
	vec4 s = sample_puff(UV);
	v_lobes = v_spin.z > 0.0 ? s.rgb : s.grb; // mirrored sprite swaps left and right
	ALBEDO = COLOR.rgb;
	AO = smoothstep(0.1, 0.9, dot(s.rgb, vec3(0.2, 0.2, 0.6)));
	ROUGHNESS = 1.0;
	ALPHA = s.a * COLOR.a * soft_fade(VERTEX, SCREEN_UV, INV_PROJECTION_MATRIX);
	ALPHA *= smoothstep(0.0, 2.0, v_frame); // no pop on the first frame
}

void light() {
	// Light direction in the sprite's own rolled frame.
	vec3 l = vec3(LIGHT.x * v_spin.x + LIGHT.y * v_spin.y, -LIGHT.x * v_spin.y + LIGHT.y * v_spin.x, LIGHT.z);
	vec3 w = l * l;
	float side = l.x > 0.0 ? v_lobes.r : v_lobes.g;
	float mean_lobe = dot(v_lobes, vec3(0.3333));
	float vert = l.y > 0.0 ? v_lobes.b : mean_lobe * (1.3 - v_lobes.b);
	float depth = l.z > 0.0 ? 0.35 + 0.65 * mean_lobe : mean_lobe * 0.6;
	float lit = w.x * side + w.y * vert + w.z * depth;
	lit = mix(smoothstep(0.15, 0.85, lit) * 0.95, 0.45, ambient_scatter * 0.5);
	DIFFUSE_LIGHT += lit * ATTENUATION * LIGHT_COLOR;
}
