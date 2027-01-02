shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;

// Small street objects, coloured per vertex. Vertex alpha marks lamps: 0 glows, 1 does not.
// Red-free body paint (vertex colour blue above 0.9) is replaced by the instance's paint.
uniform float night = 0.0;
uniform float snap_resolution = 540.0;
// rgb = body paint, a = burnt 0..1
instance uniform vec4 p_paint = vec4(0.5, 0.5, 0.5, 0.0);

varying float v_shade;

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1137));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 7.13);
}

void vertex() {
	v_shade = 0.85 + 0.25 * hash(floor(MODEL_MATRIX[3].xz * 3.0));
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	if (clip.w > 1.0) {
		vec2 ndc = floor(clip.xy / clip.w * snap_resolution + 0.5) / snap_resolution;
		POSITION = vec4(ndc * clip.w, clip.z, clip.w);
	}
}

void fragment() {
	vec3 col = COLOR.b > 0.9 ? p_paint.rgb : COLOR.rgb;
	col = pow(col, vec3(1.35)) * v_shade;
	ALBEDO = mix(col, vec3(0.05, 0.045, 0.04), p_paint.a);
	EMISSION = COLOR.rgb * (1.0 - COLOR.a) * mix(0.5, 2.6, night) * (1.0 - p_paint.a);
	ROUGHNESS = 1.0;
}
