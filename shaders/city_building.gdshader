shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// PS2-era building. One unit box stands for every building: windows, shop fronts and roof edges are
// drawn from the building's own size, on a coarse texel grid, and fade to a flat tone with distance
// so they never shimmer.
uniform float texel = 0.2;
uniform float snap_resolution = 540.0;
uniform float night = 0.0;

// xyz = size in metres, w = seed 0..1
instance uniform vec4 b_size = vec4(8.0, 12.0, 8.0, 0.0);
// x = war damage 0..1, y = 1 when collapsed to rubble, z = hit flash 0..1, w = 1 for a far skyline
instance uniform vec4 b_look = vec4(0.0);

varying vec3 v_p;
varying vec3 v_n;

void vertex() {
	v_p = (VERTEX + vec3(0.5)) * b_size.xyz;
	v_n = NORMAL;
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	if (clip.w > 1.0) {
		vec2 ndc = floor(clip.xy / clip.w * snap_resolution + 0.5) / snap_resolution;
		POSITION = vec4(ndc * clip.w, clip.z, clip.w);
	}
}

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1137));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 7.13);
}

vec3 wall_tone(float s) {
	int i = int(s * 6.999);
	if (i == 0) return vec3(0.27, 0.19, 0.115);
	if (i == 1) return vec3(0.20, 0.205, 0.20);
	if (i == 2) return vec3(0.24, 0.095, 0.055);
	if (i == 3) return vec3(0.32, 0.28, 0.19);
	if (i == 4) return vec3(0.10, 0.14, 0.18);
	if (i == 5) return vec3(0.16, 0.18, 0.10);
	return vec3(0.31, 0.215, 0.12);
}

vec3 accent_tone(float s) {
	int i = int(s * 3.999);
	if (i == 0) return vec3(0.38, 0.07, 0.035);
	if (i == 1) return vec3(0.04, 0.19, 0.20);
	if (i == 2) return vec3(0.44, 0.27, 0.04);
	return vec3(0.08, 0.17, 0.06);
}

void fragment() {
	float seed = b_size.w;
	float s1 = hash(vec2(seed * 917.0, 3.0));
	float s2 = hash(vec2(seed * 513.0, 11.0));
	vec3 wall = wall_tone(s1);
	vec3 col;
	vec3 glow = vec3(0.0);

	if (v_n.y > 0.5) {
		vec2 q = floor(v_p.xz / 0.5) * 0.5;
		vec2 edge = min(v_p.xz, b_size.xz - v_p.xz);
		float rim = 1.0 - step(0.5, min(edge.x, edge.y));
		col = mix(vec3(0.095, 0.093, 0.088) * (0.85 + 0.3 * hash(q + seed * 50.0)), wall * 0.9, rim);
	} else {
		bool side = abs(v_n.x) > 0.5;
		float u = side ? v_p.z : v_p.x;
		float width = side ? b_size.z : b_size.x;
		float face = seed * 97.0 + (side ? 31.0 : 0.0) + (v_n.x + v_n.z > 0.0 ? 13.0 : 0.0);
		float bays = max(1.0, round(width / (3.0 + s2)));
		float bay_w = width / bays;
		float y = v_p.y;
		// How many metres one pixel covers. Detail fades out before it can alias.
		float px = max(length(vec2(dFdx(u), dFdy(u))), length(vec2(dFdx(y), dFdy(y))));
		float far = smoothstep(0.35, 1.3, px);
		vec2 tp = (floor(vec2(u, y) / texel) + 0.5) * texel;
		if (px > texel) {
			tp = vec2(u, y);
		}
		float bay = floor(tp.x / bay_w);
		float floor_i = floor(tp.y / 4.0);
		vec2 f = vec2(fract(tp.x / bay_w), fract(tp.y / 4.0));
		float rnd = hash(vec2(bay + face, floor_i + face * 1.7));

		// Window shape: punched, ribbon, tall strips or a curtain grid.
		int style = int(s2 * 3.999);
		vec2 lo = vec2(0.22, 0.28);
		vec2 hi = vec2(0.78, 0.80);
		if (style == 1) { lo = vec2(0.0, 0.34); hi = vec2(1.0, 0.80); }
		if (style == 2) { lo = vec2(0.28, 0.06); hi = vec2(0.72, 1.0); }
		if (style == 3) { lo = vec2(0.06, 0.08); hi = vec2(0.94, 0.94); }
		float win = step(lo.x, f.x) * step(f.x, hi.x) * step(lo.y, f.y) * step(f.y, hi.y);
		float cover = (hi.x - lo.x) * (hi.y - lo.y);
		float top_band = step(b_size.y - 0.8, tp.y);
		win *= 1.0 - top_band;

		vec3 grime = wall * (0.86 + 0.2 * hash(floor(tp / (texel * 2.0)) + face));
		grime *= mix(0.72, 1.0, smoothstep(0.0, 9.0, y));
		grime *= 1.0 - 0.14 * step(0.93, f.y);
		// The lower half of the glass is darker, which reads as a room behind it.
		vec3 glass = mix(vec3(0.025, 0.036, 0.045), vec3(0.10, 0.13, 0.145), step(0.56, f.y)) * (0.7 + 0.6 * rnd);
		float lit = step(0.66, rnd) * night;
		vec3 near_col = mix(grime, glass, win);
		vec3 far_col = mix(wall * 0.93, vec3(0.065, 0.085, 0.095), cover * (1.0 - top_band));
		col = mix(near_col, far_col, far);
		vec3 lamp = mix(vec3(1.0, 0.72, 0.36), vec3(0.55, 0.75, 0.85), step(0.9, rnd));
		glow = lamp * mix(win * lit, cover * 0.34 * night * (1.0 - top_band), far) * 0.5;

		// Shop fronts along the street.
		if (y < 4.0 && b_look.w < 0.5) {
			vec3 accent = accent_tone(hash(vec2(floor(bay * 0.5) + face, 5.0)));
			float front = step(0.06, f.x) * step(f.x, 0.94) * step(0.12, f.y) * step(f.y, 0.64);
			float awning = step(0.68, f.y) * step(f.y, 0.86);
			float stripe = step(0.5, fract(tp.x * 1.25));
			float shut = step(0.55, rnd);
			vec3 inside = mix(vec3(0.03, 0.038, 0.042), vec3(0.15, 0.14, 0.12) * (0.8 + 0.25 * step(0.5, fract(tp.y * 2.5))), shut);
			vec3 shop = mix(grime, inside, front);
			shop = mix(shop, mix(accent, accent * 0.62, stripe), awning);
			col = mix(shop, mix(wall * 0.7, accent, 0.25), far);
			glow = vec3(1.0, 0.75, 0.42) * front * (1.0 - shut) * night * 0.45;
		}

		// War marks: blown-out patches with bare dark insides.
		float holes = hash(floor(vec2(tp.x / (bay_w * 0.5), tp.y / 2.0)) + face * 3.1);
		float hole = step(1.0 - 0.16 * b_look.x, holes);
		col = mix(col, vec3(0.015, 0.014, 0.012) + 0.025 * hash(floor(tp / texel)), hole * (1.0 - far * 0.5));
		glow *= 1.0 - hole;
	}

	if (b_look.y > 0.5) {
		vec2 q = floor(v_p.xz / 0.6);
		col = mix(vec3(0.14, 0.125, 0.105), wall, 0.3) * (0.55 + 0.7 * hash(q + seed * 9.0));
		glow = vec3(0.0);
	}
	ALBEDO = col + vec3(0.8, 0.5, 0.2) * b_look.z;
	EMISSION = glow + vec3(0.9, 0.5, 0.15) * b_look.z;
	ROUGHNESS = 1.0;
}
