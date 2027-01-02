shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// The whole city floor in one draw. A small texture says, for each 40 m cell, which edges carry a
// road (red) and what the rest of the cell is paved with (green). Everything else is drawn from that.
uniform sampler2D cells : filter_nearest, repeat_disable;
uniform vec2 origin;
uniform float count = 6.0;
uniform float texel = 0.125;

varying vec2 v_xz;

void vertex() {
	v_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1137));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 7.13);
}

float box(vec2 p, vec2 lo, vec2 hi) {
	vec2 c = (lo + hi) * 0.5;
	vec2 d = abs(p - c) - (hi - lo) * 0.5;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

// A painted line that fades out instead of breaking up when it is thinner than a pixel.
float line(float d, float half_w, float px) {
	return (1.0 - smoothstep(half_w - px * 0.5, half_w + px * 0.5, abs(d))) * min(1.0, half_w * 2.0 / px);
}

void fragment() {
	vec2 raw = v_xz - origin;
	float px = max(length(dFdx(raw)), length(dFdy(raw)));
	float far = smoothstep(0.12, 0.7, px);
	vec2 g = px > texel ? raw : (floor(raw / texel) + 0.5) * texel;
	vec2 cell = floor(g / 40.0);
	vec2 p = g - cell * 40.0 - 20.0;
	vec4 info = texture(cells, (cell + 0.5) / count);
	bool inside = all(greaterThanEqual(cell, vec2(0.0))) && all(lessThan(cell, vec2(count)));
	int mask = inside ? int(info.r * 255.0 + 0.5) : 0;
	int surface = int(info.g * 255.0 + 0.5);

	float grain = mix(hash(floor(g / texel)), 0.5, far);
	float broad = hash(floor(g / 1.5));
	float d = 99.0;
	int arms = 0;
	float paint = 0.0;
	float yellow = 0.0;
	if ((mask & 1) != 0) { d = min(d, box(p, vec2(-8.0, -60.0), vec2(8.0, 8.0))); arms++; }
	if ((mask & 2) != 0) { d = min(d, box(p, vec2(-8.0, -8.0), vec2(60.0, 8.0))); arms++; }
	if ((mask & 4) != 0) { d = min(d, box(p, vec2(-8.0, -8.0), vec2(8.0, 60.0))); arms++; }
	if ((mask & 8) != 0) { d = min(d, box(p, vec2(-60.0, -8.0), vec2(8.0, 8.0))); arms++; }

	for (int i = 0; i < 4; i++) {
		if ((mask & (1 << i)) == 0) {
			continue;
		}
		// along: metres from the middle of the cell, across: metres from the middle of the road
		float along = i == 0 ? -p.y : (i == 1 ? p.x : (i == 2 ? p.y : -p.x));
		float across = (i == 0 || i == 2) ? p.x : p.y;
		bool through = arms == 2 && (mask == 5 || mask == 10);
		float start = arms >= 3 ? 12.6 : (through ? 0.0 : 8.0);
		float on = step(start, along) * step(abs(across), 8.0);
		float dash = mix(step(fract(along / 4.0), 0.5), 0.5, far);
		yellow = max(yellow, on * line(abs(across) - 0.28, 0.1, px));
		paint = max(paint, on * line(abs(across) - 4.0, 0.09, px) * dash);
		paint = max(paint, on * line(abs(across) - 7.5, 0.08, px));
		if (arms >= 3) {
			float zebra = mix(step(fract(across / 1.3 + 0.25), 0.5), 0.5, smoothstep(0.3, 1.0, px));
			paint = max(paint, step(8.7, along) * step(along, 11.4) * step(abs(across), 7.3) * zebra * 0.9);
			paint = max(paint, line(along - 12.3, 0.2, px) * step(across * ((i == 0 || i == 1) ? 1.0 : -1.0), 0.0) * step(abs(across), 7.4));
		}
	}

	vec3 col;
	if (d < 0.0) {
		col = vec3(0.072, 0.073, 0.078) * (0.84 + 0.3 * grain);
		col *= 1.0 - 0.10 * step(0.72, broad);
		// Repair patches and the darker wheel tracks
		vec2 patch_cell = floor(g / vec2(5.0, 7.0));
		vec2 pf = fract(g / vec2(5.0, 7.0));
		float patch_on = step(0.80, hash(patch_cell)) * step(0.2, pf.x) * step(pf.x, 0.75) * step(0.25, pf.y) * step(pf.y, 0.7);
		col *= 1.0 - 0.28 * patch_on;
		float wear = 0.62 + 0.38 * step(0.3, hash(floor(g / 0.5)));
		col = mix(col, vec3(0.34, 0.33, 0.30), clamp(paint, 0.0, 1.0) * mix(wear, 0.8, far));
		col = mix(col, vec3(0.34, 0.21, 0.04), clamp(yellow, 0.0, 1.0) * mix(wear, 0.8, far));
	} else if (d < 0.4) {
		col = vec3(0.25, 0.24, 0.22) * (0.9 + 0.15 * grain);
	} else {
		float joint = max(line(fract(g.x / 1.5 + 0.5) * 1.5 - 0.75, 0.06, px), line(fract(g.y / 1.5 + 0.5) * 1.5 - 0.75, 0.06, px));
		vec3 slab = vec3(0.165, 0.155, 0.135) * (0.88 + 0.16 * broad + 0.10 * grain) * (1.0 - 0.28 * joint);
		col = slab;
		if (d > 3.0 || mask == 0) {
			if (surface == 1) {
				col = vec3(0.085, 0.086, 0.09) * (0.85 + 0.25 * grain);
				float row = step(6.8, abs(p.y)) * step(abs(p.y), 12.2) * step(abs(p.x), 15.5);
				col = mix(col, vec3(0.32, 0.31, 0.28), row * line(fract(p.x / 3.0) * 3.0 - 1.5, 0.08, px) * 0.85);
			} else if (surface == 2) {
				col = mix(vec3(0.07, 0.10, 0.03), vec3(0.12, 0.125, 0.045), broad * 0.6 + grain * 0.4);
				float walk = min(abs(p.x), abs(p.y));
				col = mix(col, slab, step(walk, 2.0));
			} else if (surface == 3) {
				col = vec3(0.16, 0.11, 0.065) * (0.78 + 0.25 * broad + 0.18 * grain);
			} else {
				col *= 0.9;
			}
		}
	}
	ALBEDO = col;
	ROUGHNESS = 1.0;
}
