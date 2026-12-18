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
uniform float ground_floor = 0.0;
uniform float daylit = 0.0;          // share of office rooms with lights on during the day    // >0: shop-front glazing up to this height

varying flat vec3 seed;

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
	float far = smoothstep(0.09, 0.3, max(fw.x, fw.y) / min(sz.x, sz.y));
	float cov = shop ? 0.8 : (window.x * window.y) / (cell.x * cell.y);
	float gm = mix(inGlass ? 1.0 : 0.0, cov, far);
	float fm = mix(inWin && !inGlass ? 1.0 : 0.0, 0.0, far);
	// ---- interior mapping: a fake room box behind every window, traced in wall space
	vec3 up_v = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	vec3 r = -VIEW;
	vec3 rt = vec3(dot(r, TANGENT), dot(r, up_v), dot(r, NORMAL));
	float rw = shop ? cell.x * 2.0 : cell.x * ceil(4.5 / cell.x);
	float rh = shop ? ground_floor : cell.y;
	float rd = shop ? 7.0 : 4.5;
	vec2 rid = vec2(floor(m.x / rw), shop ? 0.0 : id.y);
	vec3 rp = vec3(m.x - rid.x * rw, shop ? m.y : f.y, 0.0);
	float tx = abs(rt.x) < 1e-5 ? 1e9 : max(((rt.x > 0.0 ? rw : 0.0) - rp.x) / rt.x, 0.0);
	float ty = abs(rt.y) < 1e-5 ? 1e9 : max(((rt.y > 0.0 ? rh : 0.0) - rp.y) / rt.y, 0.0);
	float tz = -rd / min(rt.z, -1e-4);
	float t = min(min(tx, ty), tz);
	vec3 hp = rp + rt * t;
	float rh1 = hash(rid + seed.rg * 53.0);
	vec3 wallp = mix(vec3(0.75, 0.7, 0.62), vec3(0.55, 0.62, 0.68), step(0.5, rh1)) * mix(0.7, 1.1, fract(rh1 * 9.0));
	vec3 icol;
	if (t == tz) {
		icol = wallp * 0.8;
		// a picture / shelf on the back wall
		vec2 q = hp.xy - vec2(rw * 0.5, rh * 0.55);
		icol = mix(icol, vec3(0.2 + 0.5 * fract(rh1 * 31.0), 0.25, 0.3), step(abs(q.x), rw * 0.18) * step(abs(q.y), 0.4) * step(0.4, fract(rh1 * 5.0)));
	} else if (t == ty) {
		icol = rt.y < 0.0 ? mix(vec3(0.28, 0.18, 0.1), vec3(0.35, 0.35, 0.38), step(0.6, fract(rh1 * 3.0))) : vec3(0.85);
		// office desks: dark blocks on the floor seen through the glass
		if (rt.y < 0.0 && daylit > 0.0) {
			vec2 dk = fract(vec2(hp.x / 1.8, -hp.z / 2.2));
			icol *= mix(1.0, 0.35, step(0.15, dk.x) * step(dk.x, 0.85) * step(0.25, dk.y) * step(dk.y, 0.6));
		}
	} else {
		icol = wallp;
	}
	float depthf = clamp(-hp.z / rd, 0.0, 1.0);
	icol *= mix(1.0, 0.45, depthf);
	// ceiling lamp glow at night in lit rooms
	vec2 lc = hp.xz - vec2(rw * 0.5, -rd * 0.5);
	float lamp = exp(-dot(lc, lc) * 0.6) * step(rh - 0.01, hp.y);
	float day_l = 1.0 - night;
	float on_day = step(1.0 - daylit, fract(rh1 * 23.0)) * day_l;
	float lit_r = max(step(1.0 - seed.g, hr) * night, on_day);
	// ceiling light panels in lit rooms
	vec2 pg = fract(vec2(hp.x / 1.8, -hp.z / 1.5));
	float panel = step(rh - 0.01, hp.y) * step(0.3, pg.x) * step(pg.x, 0.7) * step(0.35, pg.y) * step(pg.y, 0.65);
	lamp = max(lamp * (1.0 - daylit), panel * step(0.01, daylit) * 0.45);
	vec3 lc_col = daylit > 0.0 ? vec3(0.92, 0.96, 1.0) : room;
	vec3 interior = icol * (0.16 * day_l + lit_r * lc_col * mix(1.4, 0.3, on_day)) + lc_col * lamp * lit_r * 3.0;
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fres = 0.04 + 0.96 * pow(1.0 - ndv, 5.0);
	vec3 g_int = (blind > 0.5 ? vec3(0.55, 0.52, 0.48) * (0.35 * day_l + lit_r) : interior) * (1.0 - fres);
	float blk = step(1.0 - seed.g, hash(floor(m / (cell * vec2(3.0, 1.0))) + seed.rg * 31.0));
	g_int = mix(g_int, vec3(1.0, 0.82, 0.6) * blk * night * 0.35 + glass_tint * 0.3 * day_l, far);
	ALBEDO = mix(mix(w_alb, frame_color, fm), glass_tint * 1.6, gm);
	METALLIC = mix(mix(orm.b, 0.6, fm), 0.45, gm);
	ROUGHNESS = mix(mix(orm.g, 0.45, fm), 0.07 + 0.05 * fract(h * 11.0), gm);
	AO = mix(orm.r, 1.0, max(gm, fm));
	NORMAL_MAP = mix(texture(wall_normal, tuv).rgb, vec3(0.5, 0.5, 1.0), max(gm, fm));
	SPECULAR = mix(0.5, 0.7, gm);
	EMISSION = g_int * gm;
}
