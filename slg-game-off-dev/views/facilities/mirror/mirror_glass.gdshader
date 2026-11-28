shader_type canvas_item;
render_mode unshaded;

uniform sampler2D opposite_room : filter_nearest;
uniform sampler2D opposite_actor : filter_nearest;
uniform vec4 window_in_opposite_room;
uniform bool oval = false;
uniform bool show_actor = false;

void fragment() {
	vec2 xy = UV * 2.0 - 1.0;
	float silhouette = oval
		? length(xy)
		: pow(pow(abs(xy.x), 6.0) + pow(abs(xy.y), 5.0), 0.2);
	float edge = 1.0 - smoothstep(0.94, 1.0, silhouette);
	float wave = sin(xy.y * 11.0 + TIME * 1.5) * 0.006;
	vec2 reflection = UV + vec2(wave, 0.0);
	vec3 room = texture(opposite_room, window_in_opposite_room.xy + reflection * window_in_opposite_room.zw).rgb;
	vec2 actor_uv = (reflection - vec2(0.10, 0.20)) / vec2(0.8, 0.70);
	vec4 actor = texture(opposite_actor, (vec2(1.0, 0.0) + clamp(actor_uv, 0.0, 0.999)) / vec2(3.0, 4.0));
	float inside_actor = step(0.0, actor_uv.x) * step(0.0, actor_uv.y) * step(actor_uv.x, 1.0) * step(actor_uv.y, 1.0);
	vec3 scene = show_actor ? mix(room, actor.rgb, actor.a * inside_actor) : room;
	float gleam = pow(max(0.0, cos((UV.x + UV.y * 0.85) * 6.2 + TIME * 0.52)), 18.0);
	scene = scene * vec3(0.74, 0.92, 1.0) + vec3(0.05, 0.08, 0.13) + gleam * vec3(0.10, 0.16, 0.18);
	COLOR = vec4(scene, edge * COLOR.a * 0.96);
}
