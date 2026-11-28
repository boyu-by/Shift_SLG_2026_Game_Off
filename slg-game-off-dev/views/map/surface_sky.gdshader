shader_type canvas_item;
render_mode unshaded;

void fragment() {
	vec4 sample_color = texture(TEXTURE, UV);
	float lightness = dot(sample_color.rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 muted = mix(vec3(lightness), sample_color.rgb, 0.60);
	vec3 atmosphere = mix(vec3(0.58, 0.69, 0.76), vec3(0.79, 0.84, 0.85), UV.y);
	COLOR = vec4(mix(muted, atmosphere, 0.22), COLOR.a);
}
