shader_type canvas_item;
render_mode unshaded;

uniform vec4 shadow : source_color = vec4(0.08, 0.07, 0.16, 1.0);
uniform vec4 key_light : source_color = vec4(1.0, 0.69, 0.38, 1.0);
uniform vec4 fill_light : source_color = vec4(0.46, 0.59, 0.89, 1.0);
uniform vec2 focus = vec2(0.5, 0.44);
uniform vec2 key_origin = vec2(0.35, 0.3);
uniform vec2 fill_origin = vec2(0.76, 0.65);
uniform float key_strength = 0.18;
uniform float fill_strength = 0.09;
uniform float edge_strength = 0.30;
uniform float stability : hint_range(0.0, 1.0) = 1.0;
uniform float elapsed = 0.0;

void fragment() {
	vec2 image_scale = vec2(1.0, 0.75);
	float edge = length((UV - focus) * vec2(1.0, 0.92));
	float shade = smoothstep(0.27, 0.73, edge) * edge_strength;
	vec2 drift = vec2(sin(elapsed * 1.9), cos(elapsed * 1.37)) * 0.018 * (1.0 - stability);
	float key = (1.0 - smoothstep(0.02, 0.46, length((UV - key_origin - drift) * image_scale))) * key_strength;
	float fill = (1.0 - smoothstep(0.05, 0.49, length((UV - fill_origin + drift) * image_scale))) * fill_strength;
	float opacity = shade + key + fill;
	vec3 light = (shadow.rgb * shade + key_light.rgb * key + fill_light.rgb * fill) / max(opacity, 0.001);
	COLOR = vec4(light, min(opacity, 0.65));
}
