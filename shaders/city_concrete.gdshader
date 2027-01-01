shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// Cast concrete for decks, ramps, columns and barriers, drawn from object-space metres.
// Upward faces can carry a road.
// xyz = size in metres, w = 1 to paint a road that runs along local Z
instance uniform vec4 c_size = vec4(1.0, 1.0, 1.0, 0.0);
// x = cracks 0..1, y = tint: 0 concrete, 1 hazard stripes, 2 to 5 container paint, z = burnt 0..1
instance uniform vec4 c_look = vec4(0.0);
uniform float texel = 0.125;

varying vec3 v_p;
varying vec3 v_n;

void vertex() {
	v_p = VERTEX * c_size.xyz;
	v_n = NORMAL;
}

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1137));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 7.13);
}

float line(float d, float half_w, float px) {
	return (1.0 - smoothstep(half_w - px * 0.5, half_w + px * 0.5, abs(d))) * min(1.0, half_w * 2.0 / px);
}

void fragment() {
	bool up = v_n.y > 0.5;
	vec2 raw = up ? v_p.xz : (abs(v_n.x) > abs(v_n.z) ? v_p.zy : v_p.xy);
	float px = max(length(dFdx(raw)), length(dFdy(raw)));
	float far = smoothstep(0.12, 0.7, px);
	vec2 g = px > texel ? raw : (floor(raw / texel) + 0.5) * texel;
	float grain = mix(hash(floor(g / texel) + 40.0), 0.5, far);
	float broad = hash(floor(g / 1.5) + 70.0);
	vec3 col = vec3(0.215, 0.205, 0.18) * (0.86 + 0.16 * broad + 0.10 * grain);
	col *= 1.0 - 0.25 * max(line(fract(g.x / 4.0) * 4.0 - 2.0, 0.05, px), line(fract(g.y / 4.0) * 4.0 - 2.0, 0.05, px));

	if (up && c_size.w > 0.5) {
		col = vec3(0.072, 0.073, 0.078) * (0.84 + 0.3 * grain) * (1.0 - 0.1 * step(0.7, broad));
		float dash = mix(step(fract(g.y / 4.0), 0.5), 0.5, far);
		col = mix(col, vec3(0.34, 0.33, 0.30), line(abs(g.x) - 5.9, 0.1, px) * 0.8);
		col = mix(col, vec3(0.34, 0.21, 0.04), line(g.x, 0.14, px) * dash * 0.9);
	}
	float kind = c_look.y;
	if (kind > 0.5 && kind < 1.5) {
		float s = step(0.5, fract((g.x + g.y) * 0.45));
		float band = up ? 0.0 : step(0.3, fract(g.y / 2.2)) * step(fract(g.y / 2.2), 0.75);
		col = mix(col, mix(vec3(0.38, 0.23, 0.03), vec3(0.03), s), band * (1.0 - far * 0.4));
	} else if (kind > 1.5) {
		vec3 paint = kind < 2.5 ? vec3(0.27, 0.07, 0.035) : (kind < 3.5 ? vec3(0.045, 0.12, 0.18) : (kind < 4.5 ? vec3(0.10, 0.14, 0.05) : vec3(0.31, 0.19, 0.05)));
		float rib = mix(step(0.5, fract(g.x / 0.5)), 0.5, smoothstep(0.1, 0.3, px));
		col = paint * (0.72 + 0.3 * rib) * (0.85 + 0.25 * grain);
		col = mix(col, vec3(0.12, 0.055, 0.025), step(0.86, hash(floor(g / 0.4))) * 0.6);
	}
	// Cracks: a few jagged dark lines that spread as damage grows.
	float jag = sin(g.y * 1.7) * 0.7 + sin(g.y * 4.3) * 0.25;
	float crack = line(fract((g.x + jag) / 3.3) * 3.3 - 1.65, 0.11, px) * step(1.0 - c_look.x, hash(floor(g / 2.0) + 9.0));
	col = mix(col, vec3(0.05), crack * step(0.01, c_look.x));
	ALBEDO = mix(col, vec3(0.06, 0.055, 0.05), c_look.z);
	ROUGHNESS = 1.0;
}
