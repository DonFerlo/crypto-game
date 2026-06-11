shader_type spatial;
// Animated molten lava: scrolling layered noise with emissive hot cracks.

uniform sampler2D noise_tex;
uniform vec3 hot_color : source_color = vec3(1.0, 0.38, 0.04);
uniform vec3 rock_color : source_color = vec3(0.06, 0.02, 0.01);
uniform float speed = 0.04;
uniform float emission_strength = 4.0;

void fragment() {
	vec2 uv = UV * 3.0;
	float n1 = texture(noise_tex, uv + vec2(TIME * speed, TIME * speed * 0.6)).r;
	float n2 = texture(noise_tex, uv * 1.7 - vec2(TIME * speed * 0.8, 0.0)).r;
	float v = n1 * 0.6 + n2 * 0.4;
	float hot = smoothstep(0.38, 0.75, v);
	ALBEDO = mix(rock_color, hot_color * 0.5, hot);
	ROUGHNESS = 0.9;
	EMISSION = hot_color * hot * emission_strength;
}
