shader_type canvas_item;
render_mode unshaded;

uniform sampler2D opposite_room : filter_nearest;
uniform sampler2D opposite_actor : filter_nearest;
uniform sampler2D glass_mask : filter_nearest, repeat_disable;
uniform vec4 window_in_opposite_room;
uniform vec2 mirror_size = vec2(1.0);
uniform bool show_actor = false;
uniform float reaction_glow = 0.0;

void fragment() {
	vec2 xy = UV * 2.0 - 1.0;
	float edge = texture(glass_mask, UV).r;
	float wave = sin(xy.y * 11.0 + TIME * 1.5) * 0.006;
	// Follow the angle of the glass in the isometric frame.
	vec2 reflection = UV + vec2(wave, -xy.x * 0.09);
	vec3 room = texture(opposite_room, window_in_opposite_room.xy + reflection * window_in_opposite_room.zw).rgb;
	// Keep the figure upright and its feet on the reflected floor.
	vec2 actor_size = vec2(0.78, 0.78 * mirror_size.x / mirror_size.y);
	vec2 actor_uv = (UV - vec2(0.11, 0.87 - actor_size.y)) / actor_size;
	vec4 actor = texture(opposite_actor, (vec2(1.0, 0.0) + clamp(actor_uv, 0.0, 0.999)) / vec2(3.0, 4.0));
	float inside_actor = step(0.0, actor_uv.x) * step(0.0, actor_uv.y) * step(actor_uv.x, 1.0) * step(actor_uv.y, 1.0);
	vec3 scene = show_actor ? mix(room, actor.rgb, actor.a * inside_actor) : room;
	float gleam = pow(max(0.0, cos((UV.x + UV.y * 0.85) * 6.2 + TIME * 0.52)), 18.0);
	scene = scene * vec3(0.74, 0.92, 1.0) + vec3(0.05, 0.08, 0.13) + gleam * vec3(0.10, 0.16, 0.18);
	scene += reaction_glow * vec3(0.11, 0.16, 0.22) * (0.35 + gleam * 0.65);
	COLOR = vec4(scene, edge * COLOR.a * 0.96);
}
