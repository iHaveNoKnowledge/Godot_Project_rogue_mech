shader_type canvas_item;
// Frosted glass behind a Mono Tactical panel (MonoFrost / FrostLayer).
// Blurs what is on screen behind the panel; the panel's own see-through
// gradient fill is drawn on top. Corners are cut like the panel's chamfer
// (top-left and bottom-right).

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform vec2 rect_size = vec2(100.0);
uniform float cut = 10.0;
uniform float radius_px = 14.0;

void fragment() {
	vec2 p = UV * rect_size;
	if (p.x + p.y < cut || (rect_size.x - p.x) + (rect_size.y - p.y) < cut) {
		discard;
	}
	vec3 acc = vec3(0.0);
	float wsum = 0.0;
	for (int x = -3; x <= 3; x++) {
		for (int y = -3; y <= 3; y++) {
			vec2 o = vec2(float(x), float(y)) / 3.0;
			float w = exp(-dot(o, o) * 2.0);
			acc += textureLod(screen_tex, SCREEN_UV + o * radius_px * SCREEN_PIXEL_SIZE, 0.0).rgb * w;
			wsum += w;
		}
	}
	COLOR = vec4(acc / wsum, 1.0);
}
