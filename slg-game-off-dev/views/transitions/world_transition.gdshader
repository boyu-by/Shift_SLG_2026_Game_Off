shader_type canvas_item;
render_mode unshaded;

uniform sampler2D scene_pixels : hint_screen_texture, filter_nearest, repeat_disable;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float needle_angle = 0.0;
uniform vec4 curtain_color : source_color = vec4(0.041, 0.036, 0.064, 1.0);
uniform vec4 edge_color : source_color = vec4(0.9, 0.69, 0.4, 1.0);
uniform vec4 trail_color : source_color = vec4(0.76, 0.62, 0.87, 1.0);

const vec2 GRID = vec2(320.0, 180.0);
const vec2 CENTER = vec2(160.0, 90.0);

float edge_side(vec2 point, vec2 start, vec2 end) {
	vec2 edge = end - start;
	vec2 offset = point - start;
	return (edge.y * offset.x - edge.x * offset.y) / length(edge);
}

float triangle(vec2 point, vec2 a, vec2 b, vec2 c) {
	return max(edge_side(point, a, b), max(edge_side(point, b, c), edge_side(point, c, a)));
}

float circle_line(float distance_from_center, float radius, float width) {
	return 1.0 - smoothstep(width * 0.15, width, abs(distance_from_center - radius));
}

float crystal_dust(vec2 pixel) {
	vec2 cell = floor(pixel / 11.0);
	float rng = fract(sin(dot(cell, vec2(127.1, 41.7))) * 13758.5453);
	vec2 mark = vec2(2.0 + floor(fract(rng * 13.7) * 8.0), 2.0 + floor(rng * 7.0));
	float dot_mask = 1.0 - step(0.72, length(mod(pixel, 11.0) - mark));
	return dot_mask * (0.16 + rng * 0.44);
}

void fragment() {
	// The closing outline follows the game's cat emblem and snaps to two logical pixels.
	vec2 pixel = floor(UV * GRID) + 0.5;
	vec2 local = pixel - CENTER;
	float radius = mix(260.0, 0.3, progress);
	vec2 point = local / radius;
	vec2 cheeks = abs((point - vec2(0.0, 0.13)) / vec2(1.0, 0.75));
	float face = pow(cheeks.x, 3.0) + pow(cheeks.y, 2.5) - 1.0;
	float left_ear = triangle(point, vec2(-0.91, -0.02), vec2(-0.89, -0.99), vec2(-0.19, -0.42));
	float right_ear = triangle(point, vec2(0.16, -0.42), vec2(0.82, -1.07), vec2(0.94, -0.02));
	float contour = min(face, min(left_ear, right_ear)) * radius;
	float covered = progress >= 1.0 ? 1.0 : step(0.0, contour);
	float edge_appear = smoothstep(0.09, 0.31, progress) * (1.0 - smoothstep(0.89, 1.0, progress));
	float edge = (1.0 - smoothstep(0.0, 2.55, abs(contour))) * edge_appear;
	float echo = (1.0 - smoothstep(0.0, 1.2, abs(contour - 9.0))) * edge_appear;

	float dist = length(local);
	float angle = atan(local.y, local.x + 0.001);
	float textile = 0.5 + 0.5 * sin(dot(pixel, vec2(0.20, 0.26)));
	float grid_filament = step(10.5, mod(pixel.x + pixel.y, 12.0))
		* step(10.5, mod(pixel.x - pixel.y, 12.0));
	float dial_lines = circle_line(dist, 47.5, 0.82) + circle_line(dist, 53.5, 0.74);
	float dial_ticks = step(0.96, cos(angle * 24.0))
		* smoothstep(49.0, 50.0, dist) * (1.0 - smoothstep(52.0, 53.0, dist));
	vec3 dark = curtain_color.rgb + vec3(0.013, 0.012, 0.020) * textile;
	dark += trail_color.rgb * (0.055 * grid_filament + 0.067 * dial_lines + 0.13 * dial_ticks);
	dark += edge_color.rgb * crystal_dust(pixel) * (0.10 + 0.30 * exp(-abs(contour) * 0.085));
	dark = mix(dark, trail_color.rgb, 0.34 * echo);
	dark = mix(dark, edge_color.rgb, 0.92 * edge);

	// The identical closed frame carries the compass while the scene swaps beneath it.
	float seal = smoothstep(0.72, 0.98, progress);
	float bezel = circle_line(dist, 19.0, 1.15) + circle_line(dist, 22.0, 0.84) * 0.53;
	float small_ticks = step(0.90, cos(angle * 8.0))
		* smoothstep(15.3, 16.2, dist) * (1.0 - smoothstep(18.0, 19.0, dist));
	vec2 direction = vec2(sin(needle_angle), -cos(needle_angle));
	vec2 side = vec2(-direction.y, direction.x);
	float along = dot(local, direction);
	float across = abs(dot(local, side));
	float needle = (1.0 - step(14.0, abs(along)))
		* (1.0 - step(max(0.45, 3.4 - abs(along) * 0.22), across));
	float hub = 1.0 - step(2.4, dist);
	dark += vec3(0.13, 0.095, 0.15) * seal * (1.0 - smoothstep(3.0, 42.0, dist));
	dark = mix(dark, edge_color.rgb, min(0.90, bezel * 0.75 + small_ticks * 0.65 + hub) * seal);
	dark = mix(dark, along >= 0.0 ? edge_color.rgb : trail_color.rgb, needle * seal * 0.93);

	if (covered < 0.5) {
		// Refraction remains confined to the moving rim so text is readable between cuts.
		float refraction = (1.0 - smoothstep(0.8, 9.0, -contour)) * edge_appear;
		vec2 ripple = normalize(local + vec2(0.001)) * refraction * 1.9 / GRID;
		vec3 scene = texture(scene_pixels, clamp(SCREEN_UV + ripple, vec2(0.0), vec2(1.0))).rgb;
		vec3 spark = mix(scene, edge_color.rgb, edge * 0.32)
			+ trail_color.rgb * (refraction * 0.06);
		COLOR = vec4(spark, min(1.0, refraction * 2.4));
	} else {
		COLOR = vec4(dark, 1.0);
	}
}
