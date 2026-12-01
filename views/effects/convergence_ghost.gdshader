shader_type canvas_item;
render_mode unshaded;

uniform vec4 edge_tint : source_color = vec4(0.66, 0.71, 1.0, 1.0);
uniform float echo_opacity : hint_range(0.0, 0.65) = 0.28;
uniform float phase = 0.0;
uniform float phase_offset = 0.0;

void fragment() {
	vec4 texel = texture(TEXTURE, UV);
	vec2 size_scale = TEXTURE_PIXEL_SIZE * 2.2;
	float around = max(
		max(texture(TEXTURE, UV + vec2(size_scale.x, 0.0)).a, texture(TEXTURE, UV - vec2(size_scale.x, 0.0)).a),
		max(texture(TEXTURE, UV + vec2(0.0, size_scale.y)).a, texture(TEXTURE, UV - vec2(0.0, size_scale.y)).a)
	);
	float edge = max(0.0, around - texel.a);
	float moving_band = fract(UV.y - phase * 0.26 + phase_offset);
	float glint = 1.0 - smoothstep(0.02, 0.125, abs(moving_band - 0.5));
	float grain = mod(floor(FRAGCOORD.x * 0.5) + floor(FRAGCOORD.y * 0.5), 2.0);
	vec3 tinted = mix(texel.rgb, edge_tint.rgb, 0.45 + glint * 0.22);
	float visibility = (0.64 + grain * 0.13 + glint * 0.18) * texel.a + edge * 0.66;
	COLOR = vec4(mix(tinted, edge_tint.rgb, edge * 0.42), echo_opacity * visibility);
}
