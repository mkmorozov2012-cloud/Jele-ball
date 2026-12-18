shader_type spatial;
render_mode cull_disabled, world_vertex_coords;

uniform sampler2D hmap : filter_linear, repeat_disable;
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform vec2 origin;
uniform vec2 size;
uniform float step;
uniform float radius;
uniform float spacing;

varying float tip;
varying vec3 base_col;
varying vec3 flower;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

vec2 hsample(vec2 xz) {
	return texture(hmap, ((xz - origin) / step + 0.5) / size).rg;
}

void vertex() {
	vec3 base = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec2 cell = floor(base.xz / spacing + 0.5);
	float r1 = hash(cell);
	float r2 = hash(cell + 17.3);
	float r3 = hash(cell + 41.9);
	vec2 jitter = (vec2(r1, r2) - 0.5) * spacing;
	vec2 xz = base.xz + jitter;
	vec2 hg = hsample(xz);
	// slope from neighbouring samples: no grass on cliffs
	float hx = hsample(xz + vec2(step, 0.0)).r - hsample(xz - vec2(step, 0.0)).r;
	float hz = hsample(xz + vec2(0.0, step)).r - hsample(xz - vec2(0.0, step)).r;
	float slope = length(vec2(hx, hz)) / (2.0 * step);
	float dens = hg.g * (1.0 - smoothstep(0.5, 0.8, slope)) * (1.0 - smoothstep(200.0, 240.0, hg.r));
	float d = length(xz - CAMERA_POSITION_WORLD.xz);
	float fade = 1.0 - smoothstep(radius * 0.35, radius, d);
	// patchy meadows: big-scale noise thins the grass
	float patchy = smoothstep(0.15, 0.6, hash(floor(xz / 9.0)) * 0.5 + hash(floor(xz / 3.0)) * 0.5);
	float keep = dens > 0.03 ? step(r3, dens * mix(0.55, 1.0, patchy)) : 0.0;
	float sc = keep * fade * mix(0.7, 1.35, r2) * mix(0.8, 1.2, patchy);
	// rotate the clump around Y by a random angle
	vec3 local = VERTEX - base;
	float a = r1 * 6.2831;
	local.xz = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * local.xz;
	tip = 1.0 - UV.y;
	local *= sc;
	// wind: gusts travel across the field
	float gust = sin(TIME * 1.7 + xz.x * 0.08 + xz.y * 0.05) * 0.5 + sin(TIME * 3.1 + xz.x * 0.3) * 0.2;
	local.xz += vec2(0.18, 0.08) * gust * tip * tip * sc;
	VERTEX = vec3(xz.x, hg.r - 0.03, xz.y) + local;
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.6));
	base_col = texture(grass_albedo, xz / 3.0).rgb * vec3(0.62, 0.9, 0.45);
	base_col *= mix(0.85, 1.15, r3);
	// wildflowers: a few clumps get coloured tips, in patches
	float fl = step(0.93, hash(cell + 7.7)) * step(0.55, hash(floor(xz / 14.0) + 3.1));
	float fc = hash(cell + 2.2);
	flower = fl * (fc < 0.33 ? vec3(0.95, 0.9, 0.85) : (fc < 0.66 ? vec3(0.95, 0.8, 0.15) : vec3(0.55, 0.35, 0.85)));
}

void fragment() {
	vec3 col = mix(base_col * 0.55, base_col * vec3(1.15, 1.2, 0.95) + vec3(0.02, 0.03, 0.0), tip);
	if (flower.r + flower.g > 0.0 && tip > 0.82) col = flower;
	ALBEDO = col;
	ROUGHNESS = 0.85;
	SPECULAR = 0.3;
	AO = mix(0.4, 1.0, tip);
	AO_LIGHT_AFFECT = 0.6;
	BACKLIGHT = vec3(0.25, 0.35, 0.1) * tip;
}
