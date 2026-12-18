// Procedural sky: blue gradient with sunset tint, sun disk and glow, drifting fbm clouds, stars at night.
shader_type sky;
render_mode use_debanding;

uniform float cloud_cover : hint_range(0.0, 1.0) = 0.5;
uniform float wind = 0.004;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p, int oct) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < oct; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 d = EYEDIR;
	vec3 s = LIGHT0_ENABLED ? LIGHT0_DIRECTION : vec3(0.0, 1.0, 0.0);
	float sun_h = s.y;
	float day = smoothstep(-0.12, 0.25, sun_h);
	float dusk = (1.0 - smoothstep(0.0, 0.35, abs(sun_h - 0.05))) * smoothstep(-0.2, 0.0, sun_h);
	float up = max(d.y, 0.0);
	float mu = dot(d, s);

	// gradient: deep zenith blue -> pale horizon, warm band around the sun at dusk
	vec3 zen = mix(vec3(0.004, 0.006, 0.018), vec3(0.11, 0.27, 0.62), day);
	vec3 hor = mix(vec3(0.02, 0.025, 0.05), vec3(0.62, 0.74, 0.88), day);
	vec3 col = mix(hor, zen, pow(up, 0.45));
	vec3 warm = vec3(1.0, 0.42, 0.14) * dusk * pow(max(mu * 0.5 + 0.5, 0.0), 3.0) * (1.0 - pow(up, 0.35));
	col += warm * 1.4;
	// mie glow and disk
	col += vec3(1.0, 0.85, 0.65) * pow(max(mu, 0.0), 12.0) * 0.35 * day;
	col += vec3(1.0, 0.95, 0.85) * smoothstep(0.9994, 0.9998, mu) * 40.0 * smoothstep(-0.05, 0.02, sun_h);
	// below the horizon: hazy ground colour
	col = mix(col, hor * 0.55, smoothstep(0.0, -0.08, d.y));

	// stars
	if (d.y > 0.0) {
		vec2 sp = d.xz / (d.y + 0.3) * 260.0;
		float st = step(0.997, hash(floor(sp))) * (0.5 + 0.5 * sin(TIME * 3.0 + hash(floor(sp) + 3.0) * 40.0));
		col += vec3(st) * (1.0 - day) * smoothstep(0.05, 0.3, d.y) * 1.5;
	}

	// clouds on a flat layer
	if (d.y > 0.01) {
		vec2 cp = d.xz / (d.y + 0.06) * 1.6 + vec2(TIME * wind, TIME * wind * 0.4);
		// the reflection cubemap gets soft, low-detail clouds (sharp ones alias in glass)
		int oct = AT_CUBEMAP_PASS ? 3 : 6;
		float n = fbm(cp, oct);
		float c = smoothstep(1.0 - cloud_cover, 1.0 - cloud_cover + 0.35, n);
		float thick = fbm(cp * 2.0 + 4.0, oct);
		vec3 lit = mix(vec3(0.05, 0.06, 0.09), vec3(1.0, 0.98, 0.95), day);
		lit = mix(lit, vec3(1.0, 0.6, 0.35), dusk * 0.7);
		vec3 shade = lit * mix(0.55, 0.85, thick) * mix(vec3(0.75, 0.8, 0.9), vec3(1.0), day * 0.3);
		vec3 cc = mix(lit, shade, smoothstep(0.3, 0.9, c * thick * 1.4));
		cc += vec3(1.0, 0.9, 0.75) * pow(max(mu, 0.0), 8.0) * 0.6 * day; // silver lining near the sun
		float fade = smoothstep(0.01, 0.18, d.y) * (AT_CUBEMAP_PASS ? smoothstep(0.05, 0.35, d.y) : 1.0);
		col = mix(col, cc, c * fade * 0.92);
	}
	COLOR = col;
}
