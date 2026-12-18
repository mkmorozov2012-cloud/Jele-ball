// Terrain for the whole map: town road grids with markings, the highway on z = 0, runways,
// and natural ground blended by state (x), height and slope: grass/forest, sand by the sea, snow and rock.
shader_type spatial;

global uniform float wetness;

uniform sampler2D asphalt_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_orm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D forest_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 towns[4];     // centre x, centre z, half size
uniform vec4 runways[4];   // centre x, centre z, half length (x), half width (z)
uniform vec4 roads[8];     // x0, z0, x1, z1: plain two-lane roads
uniform float block = 90.0;
uniform float road = 16.0;

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = NORMAL;
}

float toLine(float v, float half_c) { return v - (round((v + half_c) / block) * block - half_c); }

void fragment() {
	vec2 p = wpos.xz;
	float hr = road * 0.5;
	bool asphalt = false;
	float paint = 0.0;
	vec3 pc = vec3(0.92);
	bool inTown = false;
	for (int i = 0; i < 4; i++) {
		vec2 l = p - towns[i].xy;
		float hc = towns[i].z;
		if (abs(l.x) < hc + hr && abs(l.y) < hc + hr) {
			inTown = true;
			float dx = toLine(l.x, hc), dz = toLine(l.y, hc);
			bool roadX = abs(dx) < hr, roadZ = abs(dz) < hr;
			if (roadX || roadZ) {
				asphalt = true;
				if (!(roadX && roadZ)) {
					float across = roadX ? dx : dz, along = roadX ? l.y : l.x, toInter = abs(roadX ? dz : dx);
					if (abs(abs(across) - 0.18) < 0.08) { paint = 1.0; pc = vec3(0.95, 0.72, 0.12); }
					if (abs(abs(across) - hr * 0.5) < 0.07 && fract(along / 6.0) < 0.5) paint = 1.0;
					if (abs(abs(across) - (hr - 0.45)) < 0.07) paint = 1.0;
					float z0 = hr + 1.2;
					if (toInter > z0 && toInter < z0 + 3.2 && fract(across) < 0.5 && abs(across) < hr - 0.6) paint = 1.0;
					if (toInter > z0 + 3.6 && toInter < z0 + 4.0 && across * (roadX ? -sign(dz) : sign(dx)) > 0.3 && abs(across) < hr - 0.6) paint = 1.0;
				}
			}
		}
	}
	// highway between the states
	if (!inTown && abs(p.y) < 9.0) {
		asphalt = true;
		float a = abs(p.y);
		if (abs(a - 0.2) < 0.08) { paint = 1.0; pc = vec3(0.95, 0.72, 0.12); }
		if (abs(a - 4.4) < 0.08 && fract(p.x / 9.0) < 0.4) paint = 1.0;
		if (abs(a - 8.4) < 0.1) paint = 1.0;
	}
	for (int i = 0; i < 8; i++) {
		vec4 r = roads[i];
		if (p.x > r.x && p.x < r.z && p.y > r.y && p.y < r.w) {
			asphalt = true;
			bool alongZ = r.w - r.y > r.z - r.x;
			float across = alongZ ? p.x - (r.x + r.z) * 0.5 : p.y - (r.y + r.w) * 0.5;
			if (abs(abs(across) - 0.18) < 0.08) { paint = 1.0; pc = vec3(0.95, 0.72, 0.12); }
			if (abs(abs(across) - (hr - 0.45)) < 0.07) paint = 1.0;
		}
	}
	// runways and aprons
	for (int i = 0; i < 4; i++) {
		vec2 l = abs(p - runways[i].xy);
		if (l.x < runways[i].z && l.y < runways[i].w) {
			asphalt = true;
			float lx = p.x - runways[i].x;
			if (l.y < 0.5 && fract(lx / 50.0) < 0.5) paint = 1.0;
			if (abs(l.y - (runways[i].w - 1.5)) < 0.4) paint = 1.0;
			if (l.x > runways[i].z - 60.0 && l.x < runways[i].z - 20.0 && fract(l.y / 3.0) < 0.5 && l.y < runways[i].w - 4.0) paint = 1.0;
		}
	}
	if (asphalt) {
		vec2 uv = p / 4.0;
		vec3 a = texture(asphalt_albedo, uv).rgb;
		vec3 orm = texture(asphalt_orm, uv * 0.5).rgb;
		paint *= 0.85 + 0.15 * texture(asphalt_albedo, uv * 3.1).r;
		ALBEDO = mix(a * 0.85, pc, paint);
		ROUGHNESS = mix(mix(orm.g, 0.08, wetness), 0.55, paint);
		AO = orm.r;
		NORMAL_MAP = mix(texture(asphalt_normal, uv).rgb, vec3(0.5, 0.5, 1.0), paint * 0.7 + wetness * 0.5);
		SPECULAR = 0.5 + wetness * 0.3;
	} else {
		float x = p.x;
		float wB = smoothstep(1700.0, 2300.0, x);
		float wA = 1.0 - smoothstep(-2300.0, -1700.0, x);
		float y = wpos.y;
		float slope = 1.0 - normalize(wnorm).y;
		float big = texture(grass_albedo, p / 61.0).g;
		vec2 uv = p / 3.0;
		vec3 grass = texture(grass_albedo, uv).rgb * mix(0.75, 1.08, big) * vec3(0.62, 0.9, 0.45);
		vec3 forest = texture(forest_albedo, p / 4.0).rgb;
		grass = mix(grass, forest, wA * smoothstep(0.45, 0.6, big) * step(0.3, y));
		vec3 col = grass;
		vec3 nrm = texture(grass_normal, uv).rgb;
		float rough = 0.95;
		// beach: sand south of the metropolis near the waterline
		float sand = (1.0 - wA - wB) * smoothstep(1060.0, 1110.0, p.y);
		col = mix(col, texture(sand_albedo, p / 4.0).rgb, sand);
		nrm = mix(nrm, texture(sand_normal, p / 4.0).rgb, sand);
		// rock on slopes (biplanar so cliffs are not stretched)
		vec3 n = normalize(wnorm);
		vec3 r1 = texture(rock_albedo, wpos.xy / 8.0).rgb;
		vec3 r2 = texture(rock_albedo, wpos.zy / 8.0).rgb;
		vec3 rock = mix(r1, r2, abs(n.x) / (abs(n.x) + abs(n.z) + 1e-4));
		float rk = smoothstep(0.22, 0.4, slope);
		col = mix(col, rock, rk);
		nrm = mix(nrm, texture(rock_normal, wpos.xz / 8.0).rgb, rk);
		// snow: the whole eastern state on flat ground, everywhere above the snow line
		float snow = max(wB * (1.0 - smoothstep(0.3, 0.55, slope)), smoothstep(230.0, 300.0, y) * (1.0 - smoothstep(0.45, 0.7, slope)));
		col = mix(col, texture(snow_albedo, p / 4.0).rgb * 1.05, snow);
		nrm = mix(nrm, texture(snow_normal, p / 4.0).rgb, snow);
		rough = mix(rough, 0.6, snow);
		ALBEDO = col;
		NORMAL_MAP = nrm;
		ROUGHNESS = rough;
	}
}
