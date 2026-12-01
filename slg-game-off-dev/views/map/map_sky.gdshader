shader_type canvas_item;
render_mode unshaded;

uniform bool inner_world = false;
uniform sampler2D cloud_atlas : filter_linear, repeat_disable;
uniform sampler2D moon_atlas : filter_nearest, repeat_disable;
uniform vec2 cloud_scroll = vec2(0.0);
uniform float weather_strength : hint_range(0.0, 1.0) = 0.0;

const vec2 SOURCE_SIZE = vec2(1280.0, 720.0);
const float CLOUD_TRACK_WIDTH = 1.5;
const vec4 LARGE_CLOUD = vec4(621.0, 88.0, 356.0, 132.0);
const vec4 SMALL_CLOUD = vec4(961.0, 265.0, 210.0, 90.0);

vec4 cloud(vec2 uv, vec2 origin, vec2 size, float scroll, vec4 crop, float background_x, bool mirror) {
	vec2 local = (uv - origin) / size;
	local.x = mod(uv.x - origin.x + scroll * CLOUD_TRACK_WIDTH, CLOUD_TRACK_WIDTH) / size.x;
	if (local.x >= 1.0 || local.y < 0.0 || local.y >= 1.0) {
		return vec4(0.0);
	}
	if (mirror) {
		local.x = 1.0 - local.x;
	}
	vec2 source = crop.xy + local * crop.zw;
	vec3 daylight = texture(cloud_atlas, source / SOURCE_SIZE).rgb;
	vec3 empty_sky = texture(cloud_atlas, vec2(background_x, source.y) / SOURCE_SIZE).rgb;
	// Key each cloud against the source sky on the same row to keep its pixel edges.
	vec3 difference = daylight - empty_sky;
	vec2 edge = min(local, 1.0 - local);
	float fade = smoothstep(0.0, 0.065, edge.x) * smoothstep(0.0, 0.045, edge.y);
	float opacity = smoothstep(0.029, 0.115, length(difference)) * fade;
	float light = smoothstep(-0.08, 0.16, dot(difference, vec3(0.299, 0.587, 0.114)));
	vec3 color = inner_world
		? mix(vec3(0.28, 0.34, 0.51), vec3(0.54, 0.63, 0.83), light)
		: mix(vec3(0.61, 0.71, 0.75), vec3(0.91, 0.99, 0.99), light);
	return vec4(color, opacity);
}

float star(vec2 position, vec2 center) {
	vec2 pixel = abs(floor(position) - center);
	return 1.0 - step(1.5, pixel.x + pixel.y);
}

vec3 night_sky(vec2 uv) {
	vec2 pixel = uv * SOURCE_SIZE;
	vec3 sky = mix(vec3(0.16, 0.22, 0.39), vec3(0.39, 0.50, 0.71), uv.y);
	float stars = star(pixel, vec2(100.0, 54.0)) + star(pixel, vec2(542.0, 56.0))
		+ star(pixel, vec2(1140.0, 64.0)) + star(pixel, vec2(1104.0, 116.0)) * 0.5;
	sky = mix(sky, vec3(0.79, 0.85, 0.95), stars * 0.8);

	vec2 moon_offset = pixel - vec2(294.0, 137.0);
	float moon_mask = 1.0 - smoothstep(25.0, 54.0, length(moon_offset));
	if (moon_mask > 0.0) {
		vec2 moon_source = vec2(246.0, 137.0) + moon_offset;
		vec3 moon_art = texture(moon_atlas, moon_source / SOURCE_SIZE).rgb;
		vec3 moon_sky = texture(moon_atlas, vec2(524.0, moon_source.y) / SOURCE_SIZE).rgb;
		sky += max(vec3(0.0), moon_art - moon_sky) * moon_mask;
	}
	return sky;
}

void fragment() {
	vec3 sky = inner_world
		? night_sky(UV)
		: mix(vec3(0.71, 0.80, 0.86), vec3(0.92, 0.96, 0.96), UV.y);
	vec4 rising = cloud(UV, vec2(0.66, 0.13), vec2(0.29, 0.15), cloud_scroll.x, LARGE_CLOUD, 606.0, false);
	vec4 distant = cloud(UV, vec2(0.14, 0.26), vec2(0.17, 0.10), cloud_scroll.x, SMALL_CLOUD, 670.0, true);
	vec4 low_left = cloud(UV, vec2(-0.04, 0.62), vec2(0.33, 0.18), cloud_scroll.y, LARGE_CLOUD, 606.0, true);
	vec4 low_right = cloud(UV, vec2(0.82, 0.68), vec2(0.20, 0.13), cloud_scroll.y, SMALL_CLOUD, 670.0, false);
	float cloud_cover = mix(0.67, 1.12, weather_strength);
	sky = mix(sky, rising.rgb, rising.a * 0.57 * cloud_cover);
	sky = mix(sky, distant.rgb, distant.a * 0.52 * cloud_cover);
	sky = mix(sky, low_left.rgb, low_left.a * 0.59 * cloud_cover);
	sky = mix(sky, low_right.rgb, low_right.a * 0.56 * cloud_cover);
	if (inner_world) {
		float lane = UV.y + sin((UV.x + cloud_scroll.x) * 18.849556) * 0.032;
		float mist = smoothstep(0.48, 0.66, lane) * (1.0 - smoothstep(0.70, 0.98, lane));
		sky = mix(sky, vec3(0.58, 0.59, 0.78), mist * weather_strength * 0.30);
	}
	COLOR = vec4(sky, 1.0);
}
