shader_type canvas_item;
render_mode unshaded, blend_add;

uniform vec4 light_color : source_color = vec4(1.0, 0.63, 0.35, 1.0);
uniform vec4 reflected_color : source_color = vec4(0.39, 0.61, 1.0, 1.0);
uniform vec2 primary_origin = vec2(0.42, 0.48);
uniform vec2 secondary_origin = vec2(0.67, 0.62);
uniform vec2 spread = vec2(0.29, 0.28);
uniform vec2 drift = vec2(0.012, -0.020);
uniform float exposure : hint_range(0.0, 0.5) = 0.15;
uniform float beam_strength = 0.2;
uniform float phase = 0.0;
uniform bool outdoor = false;

const vec2 REFERENCE = vec2(640.0, 360.0);

float pool(vec2 sample_position, vec2 origin, vec2 distance_scale) {
	vec2 distance = (sample_position - origin) / distance_scale;
	return exp(-dot(distance, distance) * 2.4);
}

float dust(vec2 pixel, float clock) {
	vec2 swept = pixel - drift * REFERENCE * clock;
	vec2 cell = floor(swept / 24.0);
	vec2 tile = mod(swept, 24.0);
	float seed = fract(sin(dot(cell, vec2(79.0, 184.1))) * 19731.3);
	vec2 fleck = vec2(4.0 + seed * 15.0, 4.0 + 15.0 * fract(seed * 17.7));
	float breath = 0.50 + 0.50 * sin(clock * (0.6 + seed) + seed * 11.0);
	float shape = 1.0 - step(0.85 + step(0.83, seed) * 0.45, length(tile - floor(fleck)));
	return shape * breath * smoothstep(0.40, 0.84, seed);
}

void fragment() {
	// Screen-space lamps use painted positions. They never affect HUD alpha or touch hitboxes.
	float breath = 1.0 + cos(phase * 2.0) * 0.038 + sin(phase * 5.1) * 0.012;
	float bright_pool = pool(UV, primary_origin, spread) * breath;
	float reflected_pool = pool(UV, secondary_origin, spread * vec2(1.05, 0.83));
	float beam = 0.0;
	if (!outdoor) {
		vec2 ray_orig = primary_origin - vec2(0.085, 0.23);
		vec2 ray = UV - ray_orig;
		float line = abs(ray.x - ray.y * 0.34);
		float band = 1.0 - smoothstep(0.01 + ray.y * 0.08, 0.067 + ray.y * 0.18, line);
		float taper = smoothstep(0.0, 0.15, ray.y) * (1.0 - smoothstep(0.32, 0.64, ray.y));
		beam = band * taper * beam_strength;
	}
	float specks = dust(floor(UV * REFERENCE), floor(phase * 16.0) / 16.0);
	float concentration = clamp(bright_pool * 0.89 + reflected_pool * 0.52 + beam, 0.0, 1.0);
	float lower_haze = outdoor ? (1.0 - exp(-max(UV.y - 0.56, 0.0) * 3.0)) * 0.24 : 0.0;
	vec3 light = light_color.rgb * (bright_pool + beam)
		+ reflected_color.rgb * (reflected_pool * 0.57 + lower_haze);
	light *= exposure;
	light += mix(reflected_color.rgb, light_color.rgb, concentration) * specks * (concentration * 0.16 + 0.015);
	COLOR = vec4(light, 1.0);
}
