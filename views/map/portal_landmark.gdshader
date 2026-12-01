shader_type canvas_item;

const float ARCH_SCALE = 1.45;
const float LANDING_Y = 122.0;
const float BASE_BLEND_HEIGHT = 30.0;

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec2 source_size = 1.0 / TEXTURE_PIXEL_SIZE;
	vec2 extra = (ARCH_SCALE - 1.0) * vec2(source_size.x, LANDING_Y);
	vec2 pixel = UV * (source_size + extra) - vec2(extra.x * 0.5, extra.y);
	// Grow the arch around its center and retain the pixel placement of the rock landing.
	float rise = max(0.0, LANDING_Y - pixel.y);
	float source_y = pixel.y + rise * (1.0 - 1.0 / ARCH_SCALE);
	float width = mix(1.0, ARCH_SCALE, smoothstep(0.0, BASE_BLEND_HEIGHT, LANDING_Y - source_y));
	float center_x = source_size.x * 0.5;
	float source_x = center_x + (pixel.x - center_x) / width;
	if (source_x < 0.0 || source_x >= source_size.x) {
		COLOR = vec4(0.0);
	} else {
		COLOR = tint * texture(TEXTURE, vec2(source_x, source_y) / source_size);
	}
}
