shader_type canvas_item;
render_mode unshaded;

float glow_at(vec2 pixel, vec2 center, vec2 spread) {
	return 1.0 - smoothstep(0.0, 1.0, length((pixel - center) / spread));
}

void fragment() {
	// The boiler fire and its lamp are painted into the same layer as the shelving.
	vec2 pixel = UV / TEXTURE_PIXEL_SIZE;
	float fire = glow_at(pixel, vec2(105.0, 113.0), vec2(12.0, 10.0));
	float lamp = glow_at(pixel, vec2(85.0, 109.0), vec2(7.0, 9.0));
	float flicker = 0.04 + sin(TIME * 5.0) * 0.10 + sin(TIME * 9.3) * 0.05;
	COLOR.rgb *= 1.0 + fire * flicker + lamp * flicker * 0.6;
}
