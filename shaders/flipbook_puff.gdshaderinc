// Shared by smoke_puff and fireball: camera-facing flipbook sprites for GPUParticles3D.
// Flipbooks are 8x8 tiles: rows 0-3 hold puff A (32 frames), rows 4-7 hold puff B.
// Particle inputs (ParticleProcessMaterial): CUSTOM.x angle, CUSTOM.y age 0..1, CUSTOM.z random seed.

uniform sampler2D flipbook : filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
uniform float soft_distance = 0.6; // metres over which smoke fades into geometry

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

vec4 sample_puff(vec2 uv) {
	uv.x = (uv.x - 0.5) * v_spin.z + 0.5;
	float f = floor(v_frame);
	return mix(tile(uv, f, v_spin.w), tile(uv, f + 1.0, v_spin.w), v_frame - f);
}

// Fades the sprite where it meets geometry, the camera, and its own first frame.
float soft_fade(vec3 view_pos, vec2 screen_uv, mat4 inv_projection) {
	float raw = texture(depth_texture, screen_uv).r;
	vec4 scene = inv_projection * vec4(screen_uv * 2.0 - 1.0, raw, 1.0);
	return smoothstep(0.0, soft_distance, view_pos.z - scene.z / scene.w)
			* smoothstep(0.3, 1.5, -view_pos.z);
}
