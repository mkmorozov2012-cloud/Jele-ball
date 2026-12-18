// Ground: asphalt with lane markings, zebra crossings and stop lines inside the city grid, grass outside.
shader_type spatial;

global uniform float wetness;

uniform sampler2D asphalt_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_orm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float half_city = 450.0;
uniform float block = 90.0;
uniform float road = 16.0;
uniform float ring = 620.0;      // ring highway centre line
uniform float ring_w = 24.0;

varying vec3 wpos;

void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

// distance from v to the nearest grid line, signed
float toLine(float v) { return v - (round((v + half_city) / block) * block - half_city); }

void fragment() {
	vec2 p = wpos.xz;
	bool city = abs(p.x) < half_city + road * 0.5 && abs(p.y) < half_city + road * 0.5;
	float dx = toLine(p.x), dz = toLine(p.y);
	float hr = road * 0.5;
	bool roadX = abs(dx) < hr, roadZ = abs(dz) < hr;    // on a north-south / east-west road
	float rh = max(abs(p.x), abs(p.y));
	bool ringRoad = abs(rh - ring) < ring_w * 0.5;
	bool spoke = (abs(p.x) < 8.0 || abs(p.y) < 8.0) && rh > half_city && rh < ring;
	bool asphalt = (city && (roadX || roadZ)) || ringRoad || spoke;
	if (asphalt) {
		vec2 uv = p / 4.0;
		vec3 a = texture(asphalt_albedo, uv).rgb;
		vec3 orm = texture(asphalt_orm, uv * 0.5).rgb;
		float paint = 0.0; vec3 pc = vec3(0.92);
		if (city) {
			bool inter = roadX && roadZ;
			if (!inter) {
				float across = roadX ? dx : dz, along = roadX ? p.y : p.x, toInter = abs(roadX ? dz : dx);
				// double yellow centre line
				if (abs(abs(across) - 0.18) < 0.08) { paint = 1.0; pc = vec3(0.95, 0.72, 0.12); }
				// dashed lane lines
				if (abs(abs(across) - hr * 0.5) < 0.07 && fract(along / 6.0) < 0.5) paint = 1.0;
				// solid edge lines
				if (abs(abs(across) - (hr - 0.45)) < 0.07) paint = 1.0;
				// zebra crossings and stop lines next to the junction
				float z0 = hr + 1.2;
				if (toInter > z0 && toInter < z0 + 3.2 && fract(across / 1.0) < 0.5 && abs(across) < hr - 0.6) paint = 1.0;
				if (toInter > z0 + 3.6 && toInter < z0 + 4.0 && across * (roadX ? -sign(dz) : sign(dx)) > 0.3 && abs(across) < hr - 0.6) paint = 1.0;
			}
		} else if (ringRoad) {
			float across = rh - ring;
			if (abs(abs(across) - 0.2) < 0.08) { paint = 1.0; pc = vec3(0.95, 0.72, 0.12); }
			if (abs(abs(across) - 6.0) < 0.08 && fract((abs(p.x) > abs(p.y) ? p.y : p.x) / 8.0) < 0.45) paint = 1.0;
		}
		paint *= 0.85 + 0.15 * texture(asphalt_albedo, uv * 3.1).r; // worn paint
		ALBEDO = mix(a * 0.85, pc, paint);
		ROUGHNESS = mix(mix(orm.g, 0.08, wetness), 0.55, paint);
		AO = orm.r;
		NORMAL_MAP = mix(texture(asphalt_normal, uv).rgb, vec3(0.5, 0.5, 1.0), paint * 0.7 + wetness * 0.5);
		SPECULAR = 0.5 + wetness * 0.3;
	} else {
		vec2 uv = p / 3.0;
		ALBEDO = texture(grass_albedo, uv).rgb * mix(0.8, 1.05, texture(grass_albedo, p / 41.0).g);
		NORMAL_MAP = texture(grass_normal, uv).rgb;
		ROUGHNESS = 0.95;
	}
}
