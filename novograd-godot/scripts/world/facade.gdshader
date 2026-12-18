// Building facade: a PBR wall scan with a procedural grid of windows.
// UV is in metres (u along the wall, v up). COLOR.r = per-building seed, COLOR.g = lit-window ratio at night.
shader_type spatial;
render_mode cull_back;

global uniform float night;

uniform sampler2D wall_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_orm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 wall_tint : source_color = vec3(1.0);
uniform float tex_metres = 3.0;      // one wall texture tile, metres
uniform vec2 cell = vec2(3.2, 3.4);  // window spacing (m)
uniform vec2 window = vec2(1.6, 1.9);// window opening (m)
uniform float sill = 0.9;            // bottom of the window inside its cell (m)
uniform float frame = 0.06;          // frame width (m)
uniform vec3 glass_tint : source_color = vec3(0.09, 0.12, 0.15);
uniform vec3 frame_color : source_color = vec3(0.18, 0.18, 0.19);
uniform float ground_floor = 0.0;    // >0: shop-front glazing up to this height

varying vec3 seed;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void vertex() { seed = COLOR.rgb; }

void fragment() {
	vec2 m = UV;
	vec2 tuv = m / tex_metres;
	vec3 wall = texture(wall_albedo, tuv).rgb * wall_tint;
	vec3 orm = texture(wall_orm, tuv).rgb;
	vec2 id = floor(m / cell);
	vec2 f = m - id * cell;
	float x0 = (cell.x - window.x) * 0.5;
	bool shop = m.y < ground_floor;
	vec2 lo = shop ? vec2(0.35, 0.15) : vec2(x0, sill);
	vec2 sz = shop ? vec2(cell.x - 0.7, ground_floor - 0.6) : window;
	vec2 fl = shop ? vec2(f.x, m.y) : f;
	bool inWin = fl.x > lo.x && fl.x < lo.x + sz.x && fl.y > lo.y && fl.y < lo.y + sz.y;
	bool inGlass = fl.x > lo.x + frame && fl.x < lo.x + sz.x - frame && fl.y > lo.y + frame && fl.y < lo.y + sz.y - frame;
	float h = hash(id + seed.rg * 97.0);
	float hr = hash(vec2(floor(m.x / 6.0), id.y) + seed.rg * 97.0); // one room spans several narrow windows
	// glass: dark, glossy, faint interior; lit rooms at night
	float lit = step(1.0 - seed.g, hr) * night;
	vec3 room = mix(vec3(1.0, 0.78, 0.5), vec3(0.75, 0.85, 1.0), step(0.8, fract(hr * 13.0)));
	float blind = step(0.75, fract(h * 7.0)) * step(fl.y - lo.y, sz.y * 0.35 + fract(h * 3.0) * sz.y * 0.5);
	vec3 g_alb = glass_tint * (0.8 + 0.4 * fract(h * 5.0)) + blind * vec3(0.12);
	vec3 g_em = room * lit * (0.6 + 0.9 * fract(hr * 17.0)) * (shop ? 2.0 : 1.0);
	float grime = (1.0 - smoothstep(0.0, 2.5, m.y)) * 0.25 + smoothstep(0.0, 0.25, lo.y - fl.y) * step(fl.y, lo.y) * step(lo.x, fl.x) * step(fl.x, lo.x + sz.x) * 0.15;
	vec3 w_alb = wall * (1.0 - grime);
	// far away the window grid is smaller than a pixel: blend to its average instead of shimmering
	vec2 fw = fwidth(m);
	float far = smoothstep(0.12, 0.45, max(fw.x, fw.y) / min(sz.x, sz.y));
	float cov = shop ? 0.8 : (window.x * window.y) / (cell.x * cell.y);
	float gm = mix(inGlass ? 1.0 : 0.0, cov, far);
	float fm = mix(inWin && !inGlass ? 1.0 : 0.0, 0.0, far);
	ALBEDO = mix(mix(w_alb, frame_color, fm), g_alb, gm);
	METALLIC = mix(mix(orm.b, 0.6, fm), 0.75, gm);
	ROUGHNESS = mix(mix(orm.g, 0.45, fm), 0.04 + 0.05 * fract(h * 11.0), gm);
	AO = mix(orm.r, 1.0, max(gm, fm));
	NORMAL_MAP = mix(texture(wall_normal, tuv).rgb, vec3(0.5, 0.5, 1.0), max(gm, fm));
	SPECULAR = mix(0.5, 0.7, gm);
	EMISSION = g_em * gm;
}
