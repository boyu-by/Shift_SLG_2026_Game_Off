shader_type canvas_item;
render_mode unshaded;

uniform float frames_per_row = 7.0;

void fragment() {
	vec4 source = texture(TEXTURE, UV);
	float distance = fract(UV.x * frames_per_row);
	float value = dot(source.rgb, vec3(0.299, 0.587, 0.114));
	float wisps = smoothstep(0.43, 0.82, value);
	float fade = 1.0 - smoothstep(0.24, 0.87, distance);
	vec3 air_tint = mix(vec3(0.35, 0.57, 0.66), vec3(0.69, 0.85, 0.89), wisps);
	COLOR = vec4(air_tint, source.a * wisps * fade * 0.62);
}
