shader_type canvas_item;
render_mode unshaded;

uniform bool is_inner = false;
varying vec4 tint;

float random_cell(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 art = texture(TEXTURE, UV);
	float phase = TIME * (is_inner ? 0.35 : 0.23);
	float sky_mask = 1.0 - smoothstep(0.17, 0.49, UV.y);
	vec2 halo_center = vec2(0.28 + sin(phase) * 0.23, 0.04);
	float halo = 1.0 - smoothstep(0.04, 0.67, length(UV - halo_center));
	vec3 light = is_inner ? vec3(0.20, 0.25, 0.48) : vec3(0.54, 0.38, 0.16);
	vec3 rgb = art.rgb + light * halo * (0.03 + 0.035 * sin(phase + UV.x * 2.1));

	if (is_inner) {
		vec2 grid = UV * vec2(25.0, 30.0);
		float seed = random_cell(floor(grid));
		float flash = pow(0.5 + 0.5 * sin(phase * 1.65 + seed * 105.0), 6.0);
		vec2 spark_origin = vec2(0.18 + seed * 0.7, 0.41 + 0.13 * sin(seed * 99.0));
		float spark = 1.0 - step(0.098, length(fract(grid) - spark_origin));
		rgb += vec3(0.35, 0.44, 0.66) * spark * flash * step(0.88, seed) * sky_mask;
		float warmth = max(0.0, art.r - art.b);
		float lantern = smoothstep(0.22, 0.54, warmth) * smoothstep(0.41, 0.68, art.r);
		rgb += vec3(0.10, 0.063, 0.028) * lantern * (0.48 + 0.47 * sin(phase * 3.3 + UV.x * 46.0));
	} else {
		float band = 1.0 - smoothstep(0.035, 0.2, abs(UV.x + UV.y * 0.33 - (0.47 + 0.28 * sin(phase))));
		rgb += vec3(0.10, 0.075, 0.021) * band * sky_mask * 0.33;
	}
	COLOR = vec4(clamp(rgb, vec3(0.0), vec3(1.0)), art.a) * tint;
}
