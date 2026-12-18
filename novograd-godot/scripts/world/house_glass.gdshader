shader_type spatial;
// House window pane. UV 0..1 across the pane. COLOR.r: lit-at-night chance, COLOR.g: curtain hue seed.
global uniform float night;
varying flat vec4 wc;

void vertex() {
	wc = COLOR;
}

void fragment() {
	float cur = 1.0 - smoothstep(0.14, 0.2, UV.x) * smoothstep(0.86, 0.8, UV.x);
	vec3 ccol = mix(vec3(0.75, 0.7, 0.6), vec3(0.55, 0.3, 0.25), wc.g);
	vec3 deep = vec3(0.025, 0.03, 0.035);
	ALBEDO = mix(deep, ccol * 0.5, cur);
	ROUGHNESS = mix(0.04, 0.8, cur);
	SPECULAR = mix(0.9, 0.3, cur);
	float lit = step(0.5, wc.r) * night;
	EMISSION = lit * mix(vec3(1.0, 0.72, 0.42) * 1.6, ccol * vec3(1.0, 0.75, 0.5) * 2.2, cur) * (0.75 + 0.25 * UV.y);
}
