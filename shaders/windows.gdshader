shader_type spatial;
// Emissive window grid for skyline towers: random cells lit per building.

uniform vec3 base_color : source_color = vec3(0.02, 0.02, 0.05);
uniform vec3 window_color : source_color = vec3(0.5, 0.3, 1.0);
uniform float window_emission = 2.5;
uniform vec2 grid = vec2(6.0, 14.0);
uniform float lit_ratio = 0.45;
uniform float seed = 0.0;

void fragment() {
	vec2 cell = floor(UV * grid);
	float r = fract(sin(dot(cell + vec2(seed), vec2(12.9898, 78.233))) * 43758.5453);
	vec2 f = fract(UV * grid);
	float win = step(0.18, f.x) * step(f.x, 0.82) * step(0.25, f.y) * step(f.y, 0.75);
	float lit = step(1.0 - lit_ratio, r);
	// subtle per-window brightness variation
	float glow = mix(0.4, 1.0, fract(r * 7.31));
	ALBEDO = base_color;
	ROUGHNESS = 0.6;
	EMISSION = window_color * window_emission * win * lit * glow;
}
