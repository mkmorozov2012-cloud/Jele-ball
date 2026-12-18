shader_type spatial;
// House walls: PBR texture in metre UVs, optional paint tint from vertex COLOR,
// grime/splash at the base and faint vertical rain streaks.
uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float metres = 2.0;
uniform float paint = 0.0;
uniform float gain = 1.0;
uniform float desat = 0.0;
uniform vec3 streak_col : source_color = vec3(0.0);
uniform float streak_amt = 0.16;
uniform bool swap = false;   // texture has vertical boards; turn them horizontal

varying float ly;

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	ly = VERTEX.y;
}

void fragment() {
	vec2 uv = vec2(UV.x, -UV.y) / metres;
	if (swap) uv = uv.yx;
	vec3 a = texture(alb, uv).rgb;
	a = mix(a, vec3(dot(a, vec3(0.3, 0.59, 0.11))), desat);
	a = min(a * gain, vec3(1.0));
	a = mix(a, a * COLOR.rgb * 1.08, paint);
	float dirt = (1.0 - smoothstep(0.5, 1.7, ly)) * (0.5 + 0.5 * vn(UV * vec2(1.5, 3.0)));
	float st = smoothstep(0.55, 0.95, vn(vec2(UV.x * 2.2, ly * 0.2))) * (0.35 + 0.65 * vn(vec2(UV.x * 11.0, ly * 0.8)));
	st *= smoothstep(0.8, 2.5, ly);
	a *= 1.0 - 0.4 * dirt;
	a = mix(a, streak_col, st * streak_amt);
	a = mix(a, a * vec3(0.9, 0.82, 0.68), dirt * 0.6);
	ALBEDO = a;
	vec3 o = texture(orm, uv).rgb;
	AO = o.r;
	AO_LIGHT_AFFECT = 0.5;
	ROUGHNESS = clamp(o.g + dirt * 0.08, 0.0, 1.0);
	SPECULAR = 0.35;
	NORMAL_MAP = texture(nor, uv).rgb;
}
