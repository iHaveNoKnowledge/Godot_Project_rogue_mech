shader_type spatial;
// Lit smoke sprite for GPUParticles3D. The flipbook is baked from a 3D fluid simulation:
//   R / G / B = light reaching the puff from its right / left / top, A = opacity.
//   Rows 0-3 hold puff A (32 frames), rows 4-7 hold puff B.
// Particle inputs (ParticleProcessMaterial): CUSTOM.x angle, CUSTOM.y age 0..1, CUSTOM.z random seed.
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled, shadows_disabled;

uniform sampler2D flipbook : filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
uniform float soft_distance = 0.6; // metres over which smoke fades into geometry
uniform float ambient_scatter : hint_range(0.0, 1.0) = 0.35; // light leaking through the puff

varying flat vec4 v_spin; // cos, sin, mirror, variant row offset
varying flat float v_frame;

void vertex() {
	float a = INSTANCE_CUSTOM.x;
	float seed = INSTANCE_CUSTOM.z;
	float mirror = fract(seed * 7.31) < 0.5 ? -1.0 : 1.0;
	v_spin = vec4(cos(a), sin(a), mirror, fract(seed * 3.77) < 0.5 ? 0.0 : 4.0);
	v_frame = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0) * 30.99;
	// Particle colour already arrives linear. Scale it for light() below, which is not divided
	// by PI, and add a small floor so black smoke still shows its shape.
	COLOR.rgb = COLOR.rgb * 0.6 + 0.012;

	// Face the camera, keep the particle's own scale, then roll around the view axis.
	float size = length(MODEL_MATRIX[0].xyz);
	vec2 p = VERTEX.xy * size;
	p = vec2(p.x * v_spin.x - p.y * v_spin.y, p.x * v_spin.y + p.y * v_spin.x);
	VERTEX = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz + vec3(p, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
	MODELVIEW_MATRIX = mat4(1.0);
	MODELVIEW_NORMAL_MATRIX = mat3(1.0);
}

vec4 tile(vec2 uv, float frame, float row) {
	vec2 cell = vec2(mod(frame, 8.0), floor(frame / 8.0) + row);
	return texture(flipbook, (cell + uv) / 8.0);
}

varying vec3 v_lobes;

void fragment() {
	vec2 uv = UV;
	uv.x = (uv.x - 0.5) * v_spin.z + 0.5;
	float f = floor(v_frame);
	vec4 s = mix(tile(uv, f, v_spin.w), tile(uv, f + 1.0, v_spin.w), v_frame - f);

	float raw = texture(depth_texture, SCREEN_UV).r;
	vec4 scene = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float gap = VERTEX.z - scene.z / scene.w;
	float soft = smoothstep(0.0, soft_distance, gap) * smoothstep(0.3, 1.5, -VERTEX.z);

	v_lobes = v_spin.z > 0.0 ? s.rgb : s.grb; // mirrored sprite swaps left and right
	ALBEDO = COLOR.rgb;
	AO = smoothstep(0.1, 0.9, dot(s.rgb, vec3(0.2, 0.2, 0.6)));
	ROUGHNESS = 1.0;
	ALPHA = s.a * COLOR.a * soft;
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
