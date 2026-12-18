shader_type spatial;
render_mode cull_disabled;
// Chain-link mesh: diamond wire pattern from UV (metres), alpha-hashed coverage so it fades cleanly far away.
void fragment() {
	vec2 g = vec2(UV.x + UV.y, UV.x - UV.y) * 9.0;
	vec2 d = abs(fract(g) - 0.5);
	vec2 w = fwidth(g);
	float wire = max(1.0 - smoothstep(0.0, 0.06 + w.x, 0.5 - d.x), 1.0 - smoothstep(0.0, 0.06 + w.y, 0.5 - d.y));
	float cov = mix(wire, 0.22, smoothstep(0.15, 0.5, max(w.x, w.y)));
	ALBEDO = vec3(0.55, 0.57, 0.58);
	METALLIC = 0.7;
	ROUGHNESS = 0.45;
	ALPHA = cov;
	ALPHA_HASH_SCALE = 1.0;
}
