shader_type canvas_item;

// PS2-era look for the 3D world: blocky pixels, a limited palette with ordered dither, and a
// warm cast. Drawn on a CanvasLayer below the HUD, so the interface stays sharp.
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float block_px : hint_range(1.0, 8.0) = 3.0;
uniform float levels : hint_range(4.0, 64.0) = 24.0;
uniform float dither_strength : hint_range(0.0, 2.0) = 0.8;
uniform vec3 tint = vec3(1.03, 1.0, 0.93);

const float BAYER[16] = float[16](
	0.0, 8.0, 2.0, 10.0,
	12.0, 4.0, 14.0, 6.0,
	3.0, 11.0, 1.0, 9.0,
	15.0, 7.0, 13.0, 5.0
);

void fragment() {
	vec2 block = vec2(block_px);
	vec2 cell = floor(FRAGCOORD.xy / block);
	vec2 uv = (cell * block + block * 0.5) * SCREEN_PIXEL_SIZE;
	vec3 c = texture(screen_tex, uv).rgb * tint;

	int bx = int(mod(cell.x, 4.0));
	int by = int(mod(cell.y, 4.0));
	float threshold = (BAYER[by * 4 + bx] + 0.5) / 16.0 - 0.5;

	c = floor(c * levels + threshold * dither_strength) / levels;
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}
