shader_type spatial;
// Frosted wall lamp: glows warm after dusk (global "night" from the sky rig).
global uniform float night;
void fragment() {
	ALBEDO = vec3(0.9, 0.88, 0.8);
	ROUGHNESS = 0.3;
	EMISSION = vec3(1.0, 0.75, 0.45) * night * 6.0;
}
