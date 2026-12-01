shader_type canvas_item;
render_mode unshaded;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 shadow_color : source_color = vec4(0.045, 0.036, 0.049, 1.0);

void fragment() {
	vec2 centered = (UV - vec2(0.5)) * vec2(1.14, 0.84);
	float periphery = smoothstep(0.13, 0.69, length(centered));
	float alpha = clamp(progress + periphery * sin(progress * PI) * 0.28, 0.0, 1.0);
	COLOR = vec4(shadow_color.rgb, alpha);
}
