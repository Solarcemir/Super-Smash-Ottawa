shader_type spatial;
// One shader for every building wall.
// UV = (metres along the wall, metres above the building ground), UV2 = (wall length, building height).
// COLOR = (style hash, tint hash, window hash, glass-tower flag).
// Procedural: floor ledges, cornice, recessed windows with frames/mullions, interior mapping (rooms behind
// glass), storefronts with awnings/signs on the ground floor, curtain-wall glass towers, grime streaks.
// Wall textures are Poly Haven (CC0).

#include "res://world/city/wet.gdshaderinc"
#include "res://world/city/snow.gdshaderinc"

uniform sampler2D alb0 : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D alb1 : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D alb2 : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D nrm0 : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D nrm1 : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D nrm2 : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float floor_h = 3.2;
// Photographed facades (ambientCG, CC0), layers: 0 Facade018A, 1 Facade019A, 2 Facade020A (6 bays x 6 floors per repeat),
// 3 Facade001, 4 Facade002, 5 Facade004, 6 Facade005, 7 Facade006 (glass curtain walls).
uniform sampler2DArray fac_alb : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2DArray fac_nrm : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool photos = false;

varying vec4 hv;
varying vec2 wdim;

float h21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float rect(float v, float lo, float hi, float aa) {
	return smoothstep(lo - aa, lo + aa, v) * (1.0 - smoothstep(hi - aa, hi + aa, v));
}

void vertex() {
	hv = COLOR;
	wdim = UV2;
}

// Whole lit rooms: a cluster of cw windows (cmin..cmin+cspan-1) on one floor shares one light. Returns the light colour
// (0 = dark room). Mostly warm tungsten, some LED white and cool TV blue; per-window curtain brightness.
vec3 room_light(float bx, float fi, float seed, float cmin, float cspan, float p_lit) {
	float cw = cmin + floor(h21(vec2(fi * 0.73, seed)) * cspan);
	float off = floor(h21(vec2(fi * 1.7, seed + 3.0)) * cw);
	vec2 cid = vec2(floor((bx + off) / cw), fi) + seed;
	float lit = step(1.0 - p_lit, h21(cid));
	float k = h21(cid + 4.2);
	vec3 c = vec3(1.0, 0.7, 0.4);
	if (k > 0.96) { c = vec3(1.0, 0.35, 0.7); }
	else if (k > 0.93) { c = vec3(0.4, 1.0, 0.7); }
	else if (k > 0.9) { c = vec3(0.55, 0.72, 1.0); }
	else if (k > 0.78) { c = vec3(1.0, 0.9, 0.74); }
	else if (k > 0.5) { c = vec3(1.0, 0.78, 0.5); }
	float curtain = mix(0.3, 1.0, h21(vec2(bx, fi) + seed * 1.3));
	curtain = mix(curtain, 1.0, 0.5 * step(0.5, h21(cid + 8.0)));
	return c * curtain * lit;
}

// Average of room_light over many windows: what a window pattern too small to resolve should converge to.
vec3 room_avg(float p_lit) {
	return vec3(1.0, 0.74, 0.46) * 1.0 * p_lit;
}

// Fake room behind the glass. p = position inside the floor cell (x across, y up), W/H = cell size,
// vv = view vector toward the camera in wall space (x along, y up, z out of the wall).
vec3 interior(vec2 id, vec2 p, float W, float H, vec3 vv, vec3 lc) {
	float depth = mix(3.0, 5.5, h21(id + 7.0));
	vec3 dir = -vv;
	dir.z = min(dir.z, -0.05);
	float tx = 1e5;
	float ty = 1e5;
	if (dir.x > 1e-4) { tx = (W - p.x) / dir.x; }
	if (dir.x < -1e-4) { tx = -p.x / dir.x; }
	if (dir.y > 1e-4) { ty = (H - p.y) / dir.y; }
	if (dir.y < -1e-4) { ty = -p.y / dir.y; }
	float tz = depth / -dir.z;
	float t = min(tz, min(tx, ty));
	vec3 hit = vec3(p, 0.0) + dir * t;
	float r1 = h21(id);
	float r2 = h21(id + 3.1);
	float r3 = h21(id + 9.7);
	vec3 wallc = mix(vec3(0.72, 0.62, 0.48), vec3(0.45, 0.55, 0.64), r2) * (0.55 + 0.45 * r3);
	vec3 col = wallc * 0.85;
	if (t >= tz - 1e-4) {
		col = wallc;
		float pic = rect(hit.x, W * 0.3, W * 0.7, 0.05) * rect(hit.y, H * 0.35, H * 0.75, 0.05);
		col = mix(col, wallc * vec3(0.4, 0.5, 0.6), pic * step(0.5, r3));
		float desk = rect(hit.y, 0.0, 0.8, 0.05) * rect(hit.x, W * 0.15, W * 0.85, 0.05);
		col = mix(col, vec3(0.25, 0.17, 0.1), desk * step(0.4, r2));
	} else if (t >= ty - 1e-4) {
		col = dir.y > 0.0 ? vec3(0.85) : vec3(0.3, 0.24, 0.19);
	}
	float lit = step(0.001, max(lc.r, max(lc.g, lc.b)));
	float light = mix((0.12 + 0.22 * r2) * (1.0 - 0.85 * night), 1.1 + 0.9 * night, lit);
	vec3 tint = mix(vec3(1.0), lc / max(max(lc.r, max(lc.g, lc.b)), 1e-3), lit);
	return col * light * tint * exp(-t * 0.12);
}

void fragment() {
	// Per-building override hook (see docs/status/lookdev.md "Facade override hook"):
	// COLOR.a ~ 0 default | ~1 glass tower (legacy) | 0.1..0.9 override: family = round((a-0.1)*10), COLOR.rgb = wall colour.
	vec4 hl = hv;
	bool ovr = hv.a > 0.05 && hv.a < 0.95;
	int fam = int(floor((hv.a - 0.1) * 10.0 + 0.5));
	vec3 ovr_rgb = hv.rgb;
	if (ovr) {
		hl.g = h21(hv.rg + hv.b);
		hl.b = h21(hv.gb + 3.3);
		hl.r = fam == 0 ? 0.9 : (fam == 1 ? 0.1 : 0.5);
		hl.a = fam == 3 ? 1.0 : 0.0;
	}
	vec2 uv = UV;
	float wlen = wdim.x;
	float wh_tot = wdim.y;
	float sel = hl.r * 3.0;
	vec3 alb;
	vec3 nm;
	if (sel < 1.0) {
		vec2 t = vec2(uv.x, -uv.y) / 1.6;
		alb = texture(alb0, t).rgb;
		nm = texture(nrm0, t).xyz;
	} else if (sel < 2.0) {
		vec2 t = vec2(uv.x, -uv.y) / 3.0;
		alb = texture(alb1, t).rgb;
		nm = texture(nrm1, t).xyz;
		alb *= mix(vec3(0.95), vec3(1.0, 0.97, 0.9), step(0.5, fract(hl.g * 7.0)));
	} else {
		vec2 t = vec2(uv.x, -uv.y) / 2.5;
		alb = texture(alb2, t).rgb;
		nm = texture(nrm2, t).xyz;
		vec3 pal[4] = vec3[](vec3(1.0, 0.95, 0.85), vec3(0.88, 0.94, 1.0), vec3(1.0, 0.86, 0.74), vec3(0.8, 0.88, 0.78));
		alb *= pal[int(floor(fract(hl.g * 3.7) * 3.99))];
	}
	alb *= 0.7 + 0.4 * fract(hl.g * 13.1);
	if (ovr) {
		float det = clamp(dot(alb, vec3(0.333)) * 1.5 + 0.25, 0.45, 1.35);
		alb = ovr_rgb * det;
	}

	// grid: whole number of window columns per wall so margins are automatic
	float spacing = mix(2.8, 4.6, hl.b);
	float ncol = max(1.0, floor(wlen / spacing + 0.5));
	float sp = wlen / ncol;
	float colx = floor(uv.x / sp);
	float fx = uv.x - colx * sp;
	float fi = floor(uv.y / floor_h);
	float fy = uv.y - fi * floor_h;
	vec2 cid = vec2(colx, fi) + vec2(hl.b * 91.0, hl.g * 53.0);
	float rnd = h21(cid);
	bool tower = hl.a > 0.5;
	vec3 sc_shop = vec3(h21(vec2(hl.b * 7.0, 1.0)), h21(vec2(hl.b * 7.0, 2.0)), h21(vec2(hl.b * 7.0, 3.0)));
	float seed = hl.b * 91.0 + hl.g * 53.0;
	float p_lit = 0.06 + 0.4 * pow(h21(vec2(hl.g * 37.1, hl.b * 11.3)), 1.5);
	float vdist = length(VERTEX);
	float dfade = smoothstep(70.0, 220.0, vdist);  // stable under TAA/FSR jitter (no derivatives)
	float mpp = max(fwidth(uv.x), fwidth(uv.y));
	float nscale = mix(0.1, 1.25, night);
	bool shop = fi < 0.5 && hl.g > 0.42 && uv.y > 0.0;
	float aa = max(fwidth(uv.x), 0.002) * 1.2;
	float ab = max(fwidth(uv.y), 0.002) * 1.2;

	// floor ledges and cornice
	float ledge = rect(fy, 0.0, 0.16, ab) * step(0.5, fi + 0.5);
	float ledge_shadow = rect(fy, 0.16, 0.3, ab) * 0.5;
	float cornice = smoothstep(wh_tot - 0.55 - ab, wh_tot - 0.55 + ab, uv.y);
	float cornice_shadow = rect(uv.y, wh_tot - 0.75, wh_tot - 0.55, ab) * 0.5;
	vec3 wallc = alb;
	wallc *= 1.0 - ledge_shadow * 0.5 * float(!tower) - cornice_shadow * 0.5;
	wallc = mix(wallc, wallc * 1.15 + 0.03, max(ledge, cornice) * float(!tower));

	// window rectangle
	float sill = 0.95;
	float wht = 1.5;
	float x0 = sp * 0.5 - sp * mix(0.2, 0.34, fract(hl.b * 5.3));
	float x1 = sp - x0;
	if (shop) {
		x0 = 0.18;
		x1 = sp - 0.18;
		sill = 0.22;
		wht = 2.2;
	}
	float room_ok = float(!(ovr && fam == 4)) * step(2.4, wlen) * step(0.3, uv.y) * step(fi * floor_h + sill + wht, wh_tot - 0.95);
	float wx = fx - x0;
	float wy = fy - sill;
	float ww = x1 - x0;
	float in_win = rect(wx, 0.0, ww, aa) * rect(wy, 0.0, wht, ab) * room_ok;

	vec3 vv = vec3(dot(VIEW, TANGENT), dot(VIEW, BINORMAL), dot(VIEW, NORMAL));
	vv = normalize(vv);
	vec3 col = wallc;
	float rough = 0.85;
	float metal = 0.0;
	float spec = 0.3;
	vec3 emis = vec3(0.0);
	vec3 nrm_out = nm;

	bool photo = photos && !ovr && !tower && !shop && wlen > 2.0 && wh_tot >= 8.0 && uv.y >= floor_h * 0.98 && hl.g > 0.12;
	bool gl_photo = photos && !ovr && tower && wlen > 1.0 && uv.y > 0.1;
	if (gl_photo) {
		float lay = 3.0 + floor(fract(hl.g * 7.3) * 4.99);
		float gs = 32.0;
		if (lay > 5.5 && lay < 6.5) { gs = 15.0; }
		if (lay > 6.5) { gs = 25.6; }
		vec3 tc = vec3((uv.x + hl.b * 40.0) / gs, -uv.y / gs, lay);
		vec3 pc = texture(fac_alb, tc).rgb;
		col = mix(wallc * 0.9, pc, step(uv.y, wh_tot - 1.0));
		float lum = dot(pc, vec3(0.33, 0.33, 0.33));
		float gm = smoothstep(-0.02, 0.05, pc.b - pc.r) * smoothstep(0.5, 0.25, lum);
		float mxc = max(pc.r, max(pc.g, pc.b));
		float satc = (mxc - min(pc.r, min(pc.g, pc.b))) / max(mxc, 1e-3);
		col *= 1.0 - 0.8 * smoothstep(0.25, 0.1, satc) * smoothstep(0.3, 0.55, lum) * night;
		rough = mix(0.5, 0.22, gm);
		metal = mix(0.1, 0.4, gm);
		spec = 0.7;
		nrm_out = mix(texture(fac_nrm, tc).xyz, vec3(0.5, 0.5, 1.0), gm);
		float gmb = 0.85;  // curtain wall: whole panel is glass
		vec3 rl = room_light(floor(uv.x / 1.6), fi, seed, 3.0, 4.0, p_lit);
		float fd = dfade;
		emis = mix(rl, room_avg(p_lit), fd) * gmb * nscale;
	} else if (photo) {
		float lay = floor(hl.r * 2.999);
		float nb = max(1.0, floor(wlen / 3.2 + 0.5));
		float tu = uv.x / wlen * nb / 6.0 + floor(hl.b * 6.0) / 6.0;
		// texture floor period = 1/6 of v; window sill sits at v = 0.32/6 (mod 1/6): put it at 0.95 m above each slab
		float tv = -(uv.y - 0.95) / (floor_h * 6.0) + 0.32 / 6.0;
		vec3 tc = vec3(tu, tv, lay);
		vec3 pc = texture(fac_alb, tc).rgb;
		col = pc * (0.85 + 0.3 * fract(hl.g * 11.3));
		col = mix(col, col * 0.85, cornice);
		float lum = dot(pc, vec3(0.33, 0.33, 0.33));
		float gm = smoothstep(-0.02, 0.05, pc.b - pc.r) * smoothstep(0.5, 0.25, lum);
		// pale grey "blind" windows in the photo read as lit stripes at night and shimmer: darken them
		float mxc = max(pc.r, max(pc.g, pc.b));
		float satc = (mxc - min(pc.r, min(pc.g, pc.b))) / max(mxc, 1e-3);
		col *= 1.0 - 0.8 * smoothstep(0.25, 0.1, satc) * smoothstep(0.3, 0.55, lum) * night;
		rough = mix(0.8, 0.28, gm);
		spec = mix(0.3, 0.6, gm);
		nrm_out = mix(texture(fac_nrm, tc).xyz, vec3(0.5, 0.5, 1.0), gm);
		// analytic window rect in texture space (window centred on each bay / floor boundary, 0.62 wide): no texture detail in the light
		vec2 wq = abs(fract(vec2(tu, tv) * 6.0 + 0.5) - 0.5);
		float wsoft = 0.03 + 0.1 * dfade;
		float gmb = smoothstep(0.31 + wsoft, 0.31 - wsoft, wq.x) * smoothstep(0.31 + wsoft, 0.31 - wsoft, wq.y);
		float cellm = wlen / nb;
		vec3 rl = room_light(floor(uv.x / cellm + 0.5), fi, seed, 2.0, 3.0, p_lit);
		float fd = dfade;
		emis = mix(rl, room_avg(p_lit), fd) * gmb * nscale;
	} else if (tower) {
		float mullx = rect(fract(uv.x / 1.5), 0.0, 0.035, aa / 1.5) + rect(fract(uv.x / 1.5), 0.965, 1.0, aa / 1.5);
		float spandrel = rect(fy, 0.0, 0.9, ab);
		float edge = step(0.4, wlen) * step(0.3, uv.y) * step(uv.y, wh_tot - 1.2);
		float glass_m = edge * (1.0 - max(mullx, spandrel));
		vec3 gcol = mix(vec3(0.03, 0.07, 0.09), vec3(0.09, 0.07, 0.05), step(0.7, fract(hl.g * 5.1)));
		gcol = mix(gcol, vec3(0.03, 0.05, 0.1), step(0.35, fract(hl.g * 2.3)) * 0.7);
		if (ovr) { gcol = ovr_rgb * 0.18; }
		vec3 frame = vec3(0.07, 0.075, 0.08);
		vec3 sp_col = gcol * 0.5 + vec3(0.02);
		col = mix(wallc * 0.9, mix(frame, sp_col, spandrel * (1.0 - mullx)), edge);
		col = mix(col, gcol, glass_m);
		rough = mix(0.4, 0.04, glass_m);
		metal = mix(0.6, 0.35, glass_m);
		spec = 0.9;
		nrm_out = mix(nm, vec3(0.5, 0.5, 1.0), edge);
		// faint interior light on a few panels
		vec3 rl = room_light(floor(uv.x / 1.5), fi, seed, 3.0, 4.0, p_lit);
		float fd = dfade;
		emis = mix(rl, room_avg(p_lit), fd) * glass_m * nscale;
	} else if (in_win > 0.001) {
		// frame ring + mullion
		float fr = 0.09;
		float gl = rect(wx, fr, ww - fr, aa) * rect(wy, fr, wht - fr, ab);
		float mull = rect(abs(wx - ww * 0.5), 0.0, 0.025, aa) * step(1.25, ww);
		float transom = rect(wy, wht * 0.68, wht * 0.68 + 0.05, ab) * step(1.7, wht);
		gl *= (1.0 - max(mull, transom));
		vec3 frame_c = mix(vec3(0.07, 0.07, 0.075), vec3(0.78, 0.76, 0.72), step(0.55, fract(hl.g * 9.3)));
		// reveal shadow (window sits recessed): darker under the lintel and on the left
		float reveal = mix(0.5, 1.0, smoothstep(0.0, 0.3, wht - fr - wy)) * mix(0.75, 1.0, smoothstep(0.0, 0.25, wx - fr));
		vec3 lc = room_light(colx, fi, seed, 2.0, 3.0, p_lit);
		vec3 room = interior(cid, vec2(fx, fy), sp, floor_h, vv, lc);
		float flat_k = max(dfade, smoothstep(0.35, 0.1, abs(vv.z)));
		room = mix(room, room * 0.0 + vec3(0.2) * mix(1.0, 5.0 * float(lc.r + lc.g + lc.b > 0.001), night) * (lc + 0.2), flat_k);
		// blinds
		float blind_amt = step(0.62, h21(cid + 5.5)) * mix(0.25, 0.9, h21(cid + 12.1));
		float blind = step(wht - fr - wy, (wht - 2.0 * fr) * blind_amt) * (0.75 + 0.25 * step(0.5, fract(wy * 18.0)));
		room = mix(room, vec3(0.62, 0.58, 0.5) * mix(0.35, 0.8, h21(cid + 2.0)), blind);
		vec3 gcol = mix(vec3(0.02, 0.035, 0.05), vec3(0.06, 0.09, 0.12), rnd);
		if (shop) {
			gcol *= 0.6;
		}
		vec3 glass_base = gcol * reveal;
		col = mix(frame_c * reveal, glass_base, gl);
		float fdw = dfade;
		vec3 room_far = mix(vec3(0.05) * (1.0 - 0.7 * night), vec3(1.0, 0.74, 0.46) * 1.3, p_lit * night);
		emis = mix(room, room_far, fdw) * gl * reveal * 0.55;
		if (shop) {
			emis += mix(vec3(1.0, 0.78, 0.5), clamp(sc_shop * 1.6 + 0.15, 0.0, 1.0), 0.65) * gl * reveal * night * 0.5 * mix(step(0.45, h21(cid + 4.4)), 0.55, fdw);
		}
		rough = mix(0.5, 0.05, gl);
		spec = mix(0.4, 0.95, gl);
		nrm_out = mix(nm, vec3(0.5, 0.5, 1.0), in_win);
		col = mix(wallc, col, in_win);
		emis *= in_win;
		rough = mix(0.85, rough, in_win);
		spec = mix(0.3, spec, in_win);
	}

	// sill slab under normal windows
	float sill_m = rect(wx, -0.08, ww + 0.08, aa) * rect(wy, -0.1, 0.0, ab) * room_ok * (1.0 - float(tower)) * (1.0 - float(photo));
	col = mix(col, wallc * 1.2 + 0.04, sill_m);

	// storefront awning / sign
	if (shop && !tower) {
		vec3 sc = vec3(h21(vec2(hl.b * 7.0, 1.0)), h21(vec2(hl.b * 7.0, 2.0)), h21(vec2(hl.b * 7.0, 3.0)));
		sc = mix(vec3(0.2), sc, 0.8) * 0.8;
		float awn = rect(fy, 2.45, 2.85, ab) * step(0.5, h21(vec2(hl.g * 5.0, 4.0))) * room_ok;
		float stripe = step(0.5, fract(uv.x / 0.3));
		col = mix(col, sc * mix(0.6, 1.0, stripe), awn);
		float sign_b = rect(fy, 2.85, 3.18, ab) * step(0.3, hl.b) * step(1.5, wlen);
		col = mix(col, sc * 0.5, sign_b);
		emis += clamp(sc * 2.0, 0.0, 1.0) * sign_b * night * 1.6;
		rough = mix(rough, 0.8, max(awn, sign_b));
	}

	// vertical grime streaks and ground dirt
	float sx = floor(uv.x * 2.2);
	float streak = smoothstep(0.55, 1.0, h21(vec2(sx, 3.0 + hl.g * 17.0))) * (0.4 + 0.6 * h21(vec2(sx, 7.0)));
	float grime = mix(0.55, 1.0, smoothstep(0.0, 3.0, uv.y)) * (1.0 - 0.3 * streak * (1.0 + 1.5 * rain) * smoothstep(0.0, 6.0, wh_tot - uv.y + 6.0));
	col *= grime * (1.0 - 0.3 * wetness);
	rough = mix(rough, rough * 0.6, wetness);

	if (ovr && fam == 4) {  // oxidised copper roof / dome
		float pat = h21(floor(uv * vec2(6.0, 3.0)));
		col = mix(col, ovr_rgb * (0.8 + 0.4 * pat), 0.6);
		metal = 0.55;
		rough = 0.4;
	}
	// snow on parapets / cornices (top rim) and streaks of settled flakes on the stone
	{
		float rim = wh_tot - uv.y;
		float lip = (1.0 - smoothstep(0.0, 0.45 + 0.3 * h21(vec2(floor(uv.x * 2.0), 4.0)), rim)) * snow;
		col = mix(col, vec3(0.93, 0.96, 1.0), lip);
		rough = mix(rough, 0.6, lip);
	}
	rough = mix(rough, max(rough, 0.45), dfade);
	emis = min(emis, vec3(1.0));
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = spec;
	EMISSION = emis;
	NORMAL_MAP = nrm_out;
	NORMAL_MAP_DEPTH = 0.8 * (1.0 - 0.6 * dfade);
}
