shader_type canvas_item;

// Remove the painted plume while leaving the chimney rim and the original art intact.
uniform vec4 cutout_pixels;

void fragment() {
	vec2 pixel = UV / TEXTURE_PIXEL_SIZE;
	vec2 low = cutout_pixels.xy;
	vec2 high = low + cutout_pixels.zw;
	if (all(greaterThanEqual(pixel, low)) && all(lessThan(pixel, high))) {
		COLOR.a = 0.0;
	}
}
